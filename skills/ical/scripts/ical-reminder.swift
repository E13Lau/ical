#!/usr/bin/env swift

import EventKit
import Foundation

enum ExitCode: Int32 {
  case success = 0
  case authError = 1
  case notFound = 2
  case validationError = 3
}

enum StoreAccessError: Error {
  case denied(reason: String)
  case restricted(reason: String)
}

func authorizedStoreForReminders() async throws -> EKEventStore {
  let store = EKEventStore()
  let status = EKEventStore.authorizationStatus(for: .reminder)
  if #available(macOS 14.0, *) {
    if status == .fullAccess {
      return store
    }
  } else {
    if status == .authorized {
      return store
    }
  }
  if status == .denied {
    throw StoreAccessError.denied(reason: "Reminders access denied. Please enable permission for Terminal (or the app running this command) in System Settings → Privacy & Security → Reminders.")
  }
  if status == .restricted {
    throw StoreAccessError.restricted(reason: "Reminders access is restricted and cannot be used.")
  }
  let granted = try await withCheckedThrowingContinuation { (c: CheckedContinuation<Bool, Error>) in
    store.requestFullAccessToReminders { granted, error in
      if let error = error {
        c.resume(throwing: error)
      } else {
        c.resume(returning: granted)
      }
    }
  }
  if !granted {
    throw StoreAccessError.denied(reason: "Reminders access denied. Please enable permission in System Settings → Privacy & Security → Reminders.")
  }
  return store
}

extension EKEventStore {
  func requestFullAccessToReminders() async throws -> Bool {
    try await withCheckedThrowingContinuation { continuation in
      requestFullAccessToReminders { granted, error in
        if let error = error {
          continuation.resume(throwing: error)
        } else {
          continuation.resume(returning: granted)
        }
      }
    }
  }

  /// Wraps the callback-based EventKit API as async for convenient await usage.
  func fetchReminders(matching predicate: NSPredicate) async -> [EKReminder] {
    await withCheckedContinuation { continuation in
      fetchReminders(matching: predicate) { reminders in
        continuation.resume(returning: RemindersBox(reminders: reminders ?? []))
      }
    }.reminders
  }
}

/// Lightweight wrapper to pass non-Sendable EventKit types across concurrency boundaries.
private final class RemindersBox: @unchecked Sendable {
  let reminders: [EKReminder]

  init(reminders: [EKReminder]) {
    self.reminders = reminders
  }
}

// Date/time utilities (consistent with the calendar script)
func parseDate(_ string: String?) -> Date? {
  guard let string = string?.trimmingCharacters(in: .whitespaces), !string.isEmpty else {
    return nil
  }
  let lower = string.lowercased()
  let calendar = Calendar.current
  let todayStart = calendar.startOfDay(for: Date())
  switch lower {
  case "today": return todayStart
  case "tomorrow": return calendar.date(byAdding: .day, value: 1, to: todayStart)
  case "yesterday": return calendar.date(byAdding: .day, value: -1, to: todayStart)
  default: break
  }
  if let offsetDate = parseDateOffset(string, from: todayStart) {
    return offsetDate
  }
  let formatter = DateFormatter()
  formatter.dateFormat = "yyyy-MM-dd"
  formatter.locale = Locale(identifier: "en_US_POSIX")
  formatter.timeZone = TimeZone.current
  return formatter.date(from: string)
}

func parseDateTime(_ string: String?) -> Date? {
  guard let string = string?.trimmingCharacters(in: .whitespaces), !string.isEmpty else {
    return nil
  }
  let lower = string.lowercased()
  let calendar = Calendar.current
  let todayStart = calendar.startOfDay(for: Date())
  var baseDate: Date?
  var timePart: String?
  if lower.hasPrefix("today") {
    baseDate = todayStart
    timePart = string.dropFirst(5).trimmingCharacters(in: .whitespaces)
  } else if lower.hasPrefix("tomorrow") {
    baseDate = calendar.date(byAdding: .day, value: 1, to: todayStart)
    timePart = string.dropFirst(8).trimmingCharacters(in: .whitespaces)
  } else if lower.hasPrefix("yesterday") {
    baseDate = calendar.date(byAdding: .day, value: -1, to: todayStart)
    timePart = string.dropFirst(9).trimmingCharacters(in: .whitespaces)
  }
  if let base = baseDate, let time = timePart, !time.isEmpty {
    guard let parsed = parseTimeOnly(time) else { return nil }
    let comps = Calendar.current.dateComponents([.hour, .minute, .second], from: parsed)
    return calendar.date(
      bySettingHour: comps.hour ?? 0, minute: comps.minute ?? 0, second: comps.second ?? 0, of: base
    )
  }

  let parts = string.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
  if parts.count == 2, let offsetDate = parseDateOffset(String(parts[0]), from: todayStart) {
    let comps = Calendar.current.dateComponents(
      [.hour, .minute, .second], from: parseTimeOnly(String(parts[1])) ?? Date())
    return Calendar.current.date(
      bySettingHour: comps.hour ?? 0, minute: comps.minute ?? 0, second: comps.second ?? 0,
      of: offsetDate)
  }

  let formats = [
    "yyyy-MM-dd HH:mm",
    "yyyy-MM-dd HH:mm:ss",
    "yyyy-MM-dd'T'HH:mm:ss",
    "yyyy-MM-dd'T'HH:mm:ssZ",
    "yyyy-MM-dd'T'HH:mm:ss.SSSZ",
    "yyyy-MM-dd HH:mm:ssZ",
  ]
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: "en_US_POSIX")
  formatter.timeZone = TimeZone.current
  for format in formats {
    formatter.dateFormat = format
    if let date = formatter.date(from: string) {
      return date
    }
  }
  if #available(macOS 10.12, *) {
    let iso = ISO8601DateFormatter()
    iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = iso.date(from: string) { return date }
    iso.formatOptions = [.withInternetDateTime]
    if let date = iso.date(from: string) { return date }
  }
  return nil
}

private func parseDateOffset(_ string: String, from base: Date) -> Date? {
  let s = string.trimmingCharacters(in: .whitespaces)
  guard s.count >= 2 else { return nil }
  let signChar = s.first!
  let sign: Int
  switch signChar {
  case "+": sign = 1
  case "-": sign = -1
  default: return nil
  }
  let rest = String(s.dropFirst())
  let unitChar = rest.last
  guard let num = Int(rest.dropLast()) else { return nil }
  let value = num * sign
  let calendar = Calendar.current
  switch unitChar {
  case "d": return calendar.date(byAdding: .day, value: value, to: base)
  case "w": return calendar.date(byAdding: .weekOfYear, value: value, to: base)
  default: return nil
  }
}

private func parseTimeOnly(_ string: String) -> Date? {
  let formatter = DateFormatter()
  formatter.dateFormat = "HH:mm"
  formatter.timeZone = TimeZone.current
  if let d = formatter.date(from: string) { return d }
  formatter.dateFormat = "HH:mm:ss"
  return formatter.date(from: string)
}

func formatDateTime(_ date: Date) -> String {
  let formatter = DateFormatter()
  formatter.dateFormat = "yyyy-MM-dd HH:mm"
  formatter.timeZone = TimeZone.current
  return formatter.string(from: date)
}

func formatISO8601(_ date: Date) -> String {
  let formatter = ISO8601DateFormatter()
  formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  formatter.timeZone = TimeZone.current
  return formatter.string(from: date)
}

// Output models
struct JSONResponse<T: Encodable>: Encodable {
  let success: Bool
  let data: T?
  let error: ErrorPayload?
}

struct ErrorPayload: Encodable {
  let code: String
  let message: String
}

struct ReminderOutput: Encodable {
  let id: String
  let title: String
  let isCompleted: Bool
  let completionDate: String?
  let dueDate: String?
  let priority: Int
  let notes: String?
  let listId: String
  let listTitle: String?
  let alerts: [Int]?

  static func from(_ reminder: EKReminder) -> ReminderOutput {
    ReminderOutput(
      id: reminder.calendarItemExternalIdentifier ?? "",
      title: reminder.title ?? "",
      isCompleted: reminder.isCompleted,
      completionDate: reminder.completionDate.map { formatISO8601($0) },
      dueDate: reminder.dueDateComponents.flatMap { Calendar.current.date(from: $0) }.map {
        formatISO8601($0)
      },
      priority: Int(reminder.priority),
      notes: reminder.notes,
      listId: reminder.calendar.calendarIdentifier,
      listTitle: reminder.calendar.title,
      alerts: reminder.alarms?.map { Int(-$0.relativeOffset / 60) }
    )
  }
}

private struct EmptyData: Encodable {}

func printSuccess<T: Encodable>(data: T, json: Bool, humanBlock: () -> Void) {
  if json {
    let response = JSONResponse(success: true, data: data, error: nil)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    if #available(macOS 10.15, *) {
      encoder.dateEncodingStrategy = .iso8601
    }
    if let encoded = try? encoder.encode(response), let str = String(data: encoded, encoding: .utf8)
    {
      print(str)
    }
  } else {
    humanBlock()
  }
}

func printError(code: String, message: String, json: Bool, exitCode: Int32) -> Never {
  if json {
    let response = JSONResponse<EmptyData>(
      success: false, data: nil, error: ErrorPayload(code: code, message: message))
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    if let encoded = try? encoder.encode(response), let str = String(data: encoded, encoding: .utf8)
    {
      print(str)
    }
  } else {
    fputs("❌ \(message)\n", stderr)
  }
  exit(exitCode)
}

func printRemindersHuman(_ reminders: [EKReminder], listDescription: String) {
  print("📋 Reminders for \(listDescription) (\(reminders.count) total):\n")
  for (idx, rem) in reminders.enumerated() {
    let done = rem.isCompleted ? "✓" : "○"
    print("\(idx + 1). \(done) \(rem.title ?? "(untitled)")")
    if let comp = rem.dueDateComponents, let due = Calendar.current.date(from: comp) {
      print("   Due: \(formatDateTime(due))")
    }
    if rem.priority > 0 { print("   Priority: \(rem.priority)") }
    print("   ID: \(rem.calendarItemExternalIdentifier ?? "")")
    print("---")
  }
}

// Argument parsing
struct Parsed {
  let sub: String
  let options: [String: String]
  let flags: Set<String>
  let positionals: [String]
}

func parseArgs() -> Parsed {
  var args = CommandLine.arguments
  _ = args.removeFirst()
  let sub: String
  if let first = args.first, !first.hasPrefix("-") {
    sub = first.lowercased()
    args.removeFirst()
  } else {
    sub = "list"
  }
  var options: [String: String] = [:]
  var flags = Set<String>()
  var pos: [String] = []
  var i = 0
  while i < args.count {
    let a = args[i]
    if a.hasPrefix("--") {
      let key = String(a.dropFirst(2))
      if i + 1 < args.count, !args[i + 1].hasPrefix("-") {
        options[key] = args[i + 1]
        i += 2
      } else {
        flags.insert(key)
        i += 1
      }
    } else if a.hasPrefix("-") && a.count > 1 {
      let key = String(a.dropFirst(1))
      if i + 1 < args.count, !args[i + 1].hasPrefix("-") {
        options[key] = args[i + 1]
        i += 2
      } else {
        flags.insert(key)
        i += 1
      }
    } else {
      pos.append(a)
      i += 1
    }
  }
  return Parsed(sub: sub, options: options, flags: flags, positionals: pos)
}

func opt(_ p: Parsed, short: String? = nil, long: String) -> String? {
  if let s = short, let v = p.options[s] { return v }
  return p.options[long]
}

func optInt(_ p: Parsed, short: String? = nil, long: String) -> Int? {
  guard let s = opt(p, short: short, long: long) else { return nil }
  return Int(s)
}

func flag(_ p: Parsed, _ name: String) -> Bool {
  p.flags.contains(name)
}

func requiredPos(_ p: Parsed, index: Int, json: Bool, name: String) -> String {
  guard p.positionals.count > index else {
    printError(
      code: "VALIDATION_ERROR", message: "Missing required argument: \(name)", json: json,
      exitCode: ExitCode.validationError.rawValue)
  }
  return p.positionals[index]
}

// Subcommands: list/add/complete/delete/search
func cmdList(_ p: Parsed) async {
  let json = flag(p, "json")
  let store: EKEventStore
  do {
    store = try await authorizedStoreForReminders()
  } catch let e as StoreAccessError {
    switch e {
    case .denied(let r), .restricted(let r):
      printError(code: "AUTH_DENIED", message: r, json: json, exitCode: ExitCode.authError.rawValue)
    }
  } catch {
    printError(
      code: "AUTH_DENIED", message: error.localizedDescription, json: json,
      exitCode: ExitCode.authError.rawValue)
  }

  var calendars: [EKCalendar]? = nil
  if let listFilter = opt(p, short: "l", long: "list") {
    let allCals = store.calendars(for: .reminder)
    calendars = allCals.filter { $0.calendarIdentifier == listFilter || $0.title == listFilter }
    if calendars?.isEmpty ?? true {
      printError(
        code: "NOT_FOUND", message: "Reminder list not found: \(listFilter)", json: json,
        exitCode: ExitCode.notFound.rawValue)
    }
  }

  let predicate = store.predicateForReminders(in: calendars)
  var reminders = await store.fetchReminders(matching: predicate)

  if !flag(p, "all") && !flag(p, "completed") {
    reminders = reminders.filter { !$0.isCompleted }
  } else if flag(p, "completed") {
    reminders = reminders.filter { $0.isCompleted }
  }

  let cal = Calendar.current
  if let fromStr = opt(p, long: "due-from"), let fromDate = parseDate(fromStr) {
    reminders = reminders.filter { rem in
      guard let comp = rem.dueDateComponents, let d = cal.date(from: comp) else { return false }
      return d >= fromDate
    }
  }
  if let toStr = opt(p, long: "due-to"), let toDate = parseDate(toStr) {
    let endOfDay = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: toDate))!
    reminders = reminders.filter { rem in
      guard let comp = rem.dueDateComponents, let d = cal.date(from: comp) else { return false }
      return d < endOfDay
    }
  }

  let listDesc = opt(p, short: "l", long: "list") ?? "All"
  let outList = reminders.map { ReminderOutput.from($0) }
  printSuccess(data: outList, json: json) {
    printRemindersHuman(reminders, listDescription: listDesc)
  }
}

func cmdAdd(_ p: Parsed) async {
  let json = flag(p, "json")
  let title = requiredPos(p, index: 0, json: json, name: "title")
  let store: EKEventStore
  do {
    store = try await authorizedStoreForReminders()
  } catch let e as StoreAccessError {
    switch e {
    case .denied(let r), .restricted(let r):
      printError(code: "AUTH_DENIED", message: r, json: json, exitCode: ExitCode.authError.rawValue)
    }
  } catch {
    printError(
      code: "AUTH_DENIED", message: error.localizedDescription, json: json,
      exitCode: ExitCode.authError.rawValue)
  }

  let reminder = EKReminder(eventStore: store)
  reminder.title = title
  reminder.notes = opt(p, short: "n", long: "notes")
  reminder.priority = optInt(p, short: "p", long: "priority") ?? 0

  if let listId = opt(p, short: "l", long: "list") {
    let all = store.calendars(for: .reminder)
    if let cal = all.first(where: { $0.calendarIdentifier == listId || $0.title == listId }) {
      reminder.calendar = cal
    } else {
      reminder.calendar = store.defaultCalendarForNewReminders()
    }
  } else {
    reminder.calendar = store.defaultCalendarForNewReminders()
  }

  if let dueStr = opt(p, short: "d", long: "due"),
    let date = parseDateTime(dueStr)
      ?? parseDate(dueStr).map({ Calendar.current.startOfDay(for: $0) })
  {
    reminder.dueDateComponents = Calendar.current.dateComponents(
      [.year, .month, .day, .hour, .minute], from: date)
  }

  if let minutes = optInt(p, long: "alert") {
    reminder.addAlarm(EKAlarm(relativeOffset: Double(-minutes * 60)))
  }

  do {
    try store.save(reminder, commit: true)
  } catch {
    printError(
      code: "SAVE_FAILED", message: error.localizedDescription, json: json,
      exitCode: ExitCode.validationError.rawValue)
  }

  let out = ReminderOutput.from(reminder)
  printSuccess(data: out, json: json) {
    print("✅ Reminder created: \(title)")
  }
}

func cmdComplete(_ p: Parsed) async {
  let json = flag(p, "json")
  let id = requiredPos(p, index: 0, json: json, name: "id")
  let store: EKEventStore
  do {
    store = try await authorizedStoreForReminders()
  } catch let e as StoreAccessError {
    switch e {
    case .denied(let r), .restricted(let r):
      printError(code: "AUTH_DENIED", message: r, json: json, exitCode: ExitCode.authError.rawValue)
    }
  } catch {
    printError(
      code: "AUTH_DENIED", message: error.localizedDescription, json: json,
      exitCode: ExitCode.authError.rawValue)
  }

  guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else {
    printError(
      code: "NOT_FOUND", message: "Reminder not found with ID: \(id)", json: json,
      exitCode: ExitCode.notFound.rawValue)
  }

  let undo = flag(p, "undo")
  reminder.isCompleted = !undo
  reminder.completionDate = undo ? nil : Date()

  do {
    try store.save(reminder, commit: true)
  } catch {
    printError(
      code: "SAVE_FAILED", message: error.localizedDescription, json: json,
      exitCode: ExitCode.validationError.rawValue)
  }

  let out = ReminderOutput.from(reminder)
  printSuccess(data: out, json: json) {
    print(undo ? "✅ Marked incomplete: \(reminder.title ?? id)" : "✅ Marked complete: \(reminder.title ?? id)")
  }
}

func cmdDelete(_ p: Parsed) async {
  let json = flag(p, "json")
  let id = requiredPos(p, index: 0, json: json, name: "id")
  let store: EKEventStore
  do {
    store = try await authorizedStoreForReminders()
  } catch let e as StoreAccessError {
    switch e {
    case .denied(let r), .restricted(let r):
      printError(code: "AUTH_DENIED", message: r, json: json, exitCode: ExitCode.authError.rawValue)
    }
  } catch {
    printError(
      code: "AUTH_DENIED", message: error.localizedDescription, json: json,
      exitCode: ExitCode.authError.rawValue)
  }

  guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else {
    printError(
      code: "NOT_FOUND", message: "Reminder not found with ID: \(id)", json: json,
      exitCode: ExitCode.notFound.rawValue)
  }

  do {
    try store.remove(reminder, commit: true)
  } catch {
    printError(
      code: "DELETE_FAILED", message: error.localizedDescription, json: json,
      exitCode: ExitCode.validationError.rawValue)
  }

  printSuccess(data: ["deleted": id], json: json) {
    print("✅ Reminder deleted: \(id)")
  }
}

func cmdSearch(_ p: Parsed) async {
  let json = flag(p, "json")
  let keyword = requiredPos(p, index: 0, json: json, name: "keyword")
  let store: EKEventStore
  do {
    store = try await authorizedStoreForReminders()
  } catch let e as StoreAccessError {
    switch e {
    case .denied(let r), .restricted(let r):
      printError(code: "AUTH_DENIED", message: r, json: json, exitCode: ExitCode.authError.rawValue)
    }
  } catch {
    printError(
      code: "AUTH_DENIED", message: error.localizedDescription, json: json,
      exitCode: ExitCode.authError.rawValue)
  }

  var calendars: [EKCalendar]? = nil
  if let listFilter = opt(p, long: "list") {
    let allCals = store.calendars(for: .reminder)
    calendars = allCals.filter { $0.calendarIdentifier == listFilter || $0.title == listFilter }
  }

  let predicate = store.predicateForReminders(in: calendars)
  let allReminders = await store.fetchReminders(matching: predicate)
  let kw = keyword.lowercased()
  let filtered = allReminders.filter { rem in
    (rem.title?.lowercased().contains(kw) ?? false)
      || (rem.notes?.lowercased().contains(kw) ?? false)
  }
  let limit = optInt(p, long: "limit") ?? 20
  let limited = Array(filtered.prefix(limit))

  let outList = limited.map { ReminderOutput.from($0) }
  printSuccess(data: outList, json: json) {
    print("🔍 Reminders matching \"\(keyword)\" (\(limited.count) results):\n")
    printRemindersHuman(limited, listDescription: "Search results")
  }
}

// Main entry point
let parsed = parseArgs()
Task {
  switch parsed.sub {
  case "list": await cmdList(parsed)
  case "add": await cmdAdd(parsed)
  case "complete": await cmdComplete(parsed)
  case "delete": await cmdDelete(parsed)
  case "search": await cmdSearch(parsed)
  default:
    fputs("Unknown subcommand: \(parsed.sub). Available: list/add/complete/delete/search\n", stderr)
    exit(ExitCode.validationError.rawValue)
  }
  exit(ExitCode.success.rawValue)
}
RunLoop.main.run()
