#!/usr/bin/env swift

import Foundation
import EventKit

// Exit codes
enum ExitCode: Int32 {
  case success = 0
  case authError = 1
  case notFound = 2
  case validationError = 3
}

// Authorization
enum StoreAccessError: Error {
  case denied(reason: String)
  case restricted(reason: String)
}

func authorizedStoreForEvents() async throws -> EKEventStore {
  let store = EKEventStore()
  let status = EKEventStore.authorizationStatus(for: .event)
  if status == .fullAccess || status == .authorized {
    return store
  }
  if status == .denied {
    throw StoreAccessError.denied(reason: "Calendar access denied. Please enable permission for Terminal (or the app running this command) in System Settings → Privacy & Security → Calendars.")
  }
  if status == .restricted {
    throw StoreAccessError.restricted(reason: "Calendar access is restricted (e.g. parental controls) and cannot be used.")
  }
  let granted = try await withCheckedThrowingContinuation { (c: CheckedContinuation<Bool, Error>) in
    store.requestFullAccessToEvents { granted, error in
      if let error = error {
        c.resume(throwing: error)
      } else {
        c.resume(returning: granted)
      }
    }
  }
  if !granted {
    throw StoreAccessError.denied(reason: "Calendar access denied. Please enable permission in System Settings → Privacy & Security → Calendars.")
  }
  return store
}

// Date/time utilities
func parseDate(_ string: String?) -> Date? {
  guard let string = string?.trimmingCharacters(in: .whitespaces), !string.isEmpty else { return nil }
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
  guard let string = string?.trimmingCharacters(in: .whitespaces), !string.isEmpty else { return nil }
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
    return calendar.date(bySettingHour: comps.hour ?? 0, minute: comps.minute ?? 0, second: comps.second ?? 0, of: base)
  }

  let parts = string.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
  if parts.count == 2, let offsetDate = parseDateOffset(String(parts[0]), from: todayStart) {
    let comps = Calendar.current.dateComponents([.hour, .minute, .second], from: parseTimeOnly(String(parts[1])) ?? Date())
    return Calendar.current.date(bySettingHour: comps.hour ?? 0, minute: comps.minute ?? 0, second: comps.second ?? 0, of: offsetDate)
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

func formatDateFull(_ date: Date) -> String {
  let formatter = DateFormatter()
  formatter.dateFormat = "yyyy-MM-dd"
  formatter.timeZone = TimeZone.current
  return formatter.string(from: date)
}

func formatTime(_ date: Date) -> String {
  let formatter = DateFormatter()
  formatter.dateFormat = "HH:mm"
  formatter.timeZone = TimeZone.current
  return formatter.string(from: date)
}

func formatISO8601(_ date: Date) -> String {
  let formatter = ISO8601DateFormatter()
  formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  formatter.timeZone = TimeZone.current
  return formatter.string(from: date)
}

// Output models and helpers
struct JSONResponse<T: Encodable>: Encodable {
  let success: Bool
  let data: T?
  let error: ErrorPayload?
}

struct ErrorPayload: Encodable {
  let code: String
  let message: String
}

struct EventOutput: Encodable {
  let id: String
  let title: String
  let start: String
  let end: String
  let isAllDay: Bool
  let location: String?
  let notes: String?
  let url: String?
  let calendarId: String
  let calendarTitle: String?
  let alerts: [Int]?

  static func from(_ event: EKEvent) -> EventOutput {
    EventOutput(
      id: event.eventIdentifier ?? "",
      title: event.title ?? "",
      start: formatISO8601(event.startDate),
      end: formatISO8601(event.endDate),
      isAllDay: event.isAllDay,
      location: event.location,
      notes: event.notes,
      url: event.url?.absoluteString,
      calendarId: event.calendar.calendarIdentifier,
      calendarTitle: event.calendar.title,
      alerts: event.alarms?.map { Int(-$0.relativeOffset / 60) }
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
    if let encoded = try? encoder.encode(response), let str = String(data: encoded, encoding: .utf8) {
      print(str)
    }
  } else {
    humanBlock()
  }
}

func printError(code: String, message: String, json: Bool, exitCode: Int32) -> Never {
  if json {
    let response = JSONResponse<EmptyData>(success: false, data: nil, error: ErrorPayload(code: code, message: message))
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    if let encoded = try? encoder.encode(response), let str = String(data: encoded, encoding: .utf8) {
      print(str)
    }
  } else {
    fputs("❌ \(message)\n", stderr)
  }
  exit(exitCode)
}

func printEventsHuman(_ events: [EKEvent], dateDescription: String) {
  print("📅 Events for \(dateDescription) (\(events.count) total):\n")
  for (idx, event) in events.enumerated() {
    print("\(idx + 1). \(event.title ?? "(untitled)")")
    if event.isAllDay {
      print("   All day")
    } else {
      print("   Time: \(formatTime(event.startDate)) - \(formatTime(event.endDate))")
    }
    if let loc = event.location { print("   Location: \(loc)") }
    if let notes = event.notes, !notes.isEmpty { print("   Notes: \(notes)") }
    print("   ID: \(event.eventIdentifier ?? "")")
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
    printError(code: "VALIDATION_ERROR", message: "Missing required argument: \(name)", json: json, exitCode: ExitCode.validationError.rawValue)
  }
  return p.positionals[index]
}

// Subcommand implementations
func cmdList(_ p: Parsed) async {
  let json = flag(p, "json")
  let store: EKEventStore
  do {
    store = try await authorizedStoreForEvents()
  } catch let e as StoreAccessError {
    switch e {
    case .denied(let r), .restricted(let r):
      printError(code: "AUTH_DENIED", message: r, json: json, exitCode: ExitCode.authError.rawValue)
    }
  } catch {
    printError(code: "AUTH_DENIED", message: error.localizedDescription, json: json, exitCode: ExitCode.authError.rawValue)
  }

  let cal = Calendar.current
  let start: Date
  let end: Date
  if let fromStr = opt(p, long: "from"),
     let toStr = opt(p, long: "to"),
     let f = parseDate(fromStr),
     let t = parseDate(toStr) {
    start = cal.startOfDay(for: f)
    end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: t))!
  } else if let d = parseDate(opt(p, short: "d", long: "date")) ?? (opt(p, long: "from") == nil && opt(p, long: "to") == nil ? Date() : nil) {
    start = cal.startOfDay(for: d)
    end = cal.date(byAdding: .day, value: 1, to: start)!
  } else {
    printError(code: "VALIDATION_ERROR", message: "Please provide --date or both --from and --to", json: json, exitCode: ExitCode.validationError.rawValue)
  }

  var calendars: [EKCalendar]? = nil
  if let calFilter = opt(p, short: "c", long: "calendar") {
    let all = store.calendars(for: .event)
    calendars = all.filter { $0.calendarIdentifier == calFilter || $0.title == calFilter }
    if calendars?.isEmpty ?? true {
      printError(code: "NOT_FOUND", message: "Calendar not found: \(calFilter)", json: json, exitCode: ExitCode.notFound.rawValue)
    }
  }

  let predicate = store.predicateForEvents(withStart: start, end: end, calendars: calendars)
  let events = store.events(matching: predicate)
  let list = events.map { EventOutput.from($0) }
  let desc = opt(p, long: "from") != nil && opt(p, long: "to") != nil ? "\(formatDateFull(start)) to \(formatDateFull(end))" : formatDateFull(start)
  printSuccess(data: list, json: json) {
    printEventsHuman(events, dateDescription: desc)
  }
}

func cmdAdd(_ p: Parsed) async {
  let json = flag(p, "json")
  let title = requiredPos(p, index: 0, json: json, name: "title")
  guard let startStr = opt(p, short: "s", long: "start"),
        let endStr = opt(p, short: "e", long: "end") else {
    printError(code: "VALIDATION_ERROR", message: "Both --start and --end are required", json: json, exitCode: ExitCode.validationError.rawValue)
  }

  let store: EKEventStore
  do {
    store = try await authorizedStoreForEvents()
  } catch let e as StoreAccessError {
    switch e {
    case .denied(let r), .restricted(let r):
      printError(code: "AUTH_DENIED", message: r, json: json, exitCode: ExitCode.authError.rawValue)
    }
  } catch {
    printError(code: "AUTH_DENIED", message: error.localizedDescription, json: json, exitCode: ExitCode.authError.rawValue)
  }

  guard let startDate = parseDateTime(startStr), let endDate = parseDateTime(endStr) else {
    printError(code: "VALIDATION_ERROR", message: "Invalid date format. Use yyyy-MM-dd HH:mm, today 14:00, etc.", json: json, exitCode: ExitCode.validationError.rawValue)
  }

  let event = EKEvent(eventStore: store)
  event.title = title
  event.startDate = startDate
  event.endDate = endDate
  event.isAllDay = flag(p, "all-day")
  event.location = opt(p, short: "l", long: "location")
  event.notes = opt(p, short: "n", long: "notes")
  if let u = opt(p, long: "url"), let urlObj = URL(string: u) { event.url = urlObj }
  if let calId = opt(p, short: "c", long: "calendar") {
    let all = store.calendars(for: .event)
    if let cal = all.first(where: { $0.calendarIdentifier == calId || $0.title == calId }) {
      event.calendar = cal
    } else {
      event.calendar = store.defaultCalendarForNewEvents
    }
  } else {
    event.calendar = store.defaultCalendarForNewEvents
  }
  if let minutes = optInt(p, long: "alert") {
    event.addAlarm(EKAlarm(relativeOffset: Double(-minutes * 60)))
  }

  do {
    try store.save(event, span: .thisEvent)
  } catch {
    printError(code: "SAVE_FAILED", message: error.localizedDescription, json: json, exitCode: ExitCode.validationError.rawValue)
  }

  let out = EventOutput.from(event)
  printSuccess(data: out, json: json) {
    print("✅ Event created: \(title)")
  }
}

func cmdUpdate(_ p: Parsed) async {
  let json = flag(p, "json")
  let id = requiredPos(p, index: 0, json: json, name: "id")
  let store: EKEventStore
  do {
    store = try await authorizedStoreForEvents()
  } catch let e as StoreAccessError {
    switch e {
    case .denied(let r), .restricted(let r):
      printError(code: "AUTH_DENIED", message: r, json: json, exitCode: ExitCode.authError.rawValue)
    }
  } catch {
    printError(code: "AUTH_DENIED", message: error.localizedDescription, json: json, exitCode: ExitCode.authError.rawValue)
  }

  guard let event = store.event(withIdentifier: id) else {
    printError(code: "NOT_FOUND", message: "Event not found with ID: \(id)", json: json, exitCode: ExitCode.notFound.rawValue)
  }

  if let t = opt(p, short: "t", long: "t") { event.title = t }
  if let s = opt(p, short: "s", long: "s"), let d = parseDateTime(s) { event.startDate = d }
  if let e = opt(p, short: "e", long: "e"), let d = parseDateTime(e) { event.endDate = d }
  if let l = opt(p, short: "l", long: "l") { event.location = l }
  if let n = opt(p, short: "n", long: "n") { event.notes = n }
  if let u = opt(p, long: "url") { event.url = URL(string: u) }

  do {
    try store.save(event, span: .thisEvent)
  } catch {
    printError(code: "SAVE_FAILED", message: error.localizedDescription, json: json, exitCode: ExitCode.validationError.rawValue)
  }

  let out = EventOutput.from(event)
  printSuccess(data: out, json: json) {
    print("✅ Event updated: \(event.title ?? id)")
  }
}

func cmdDelete(_ p: Parsed) async {
  let json = flag(p, "json")
  let id = requiredPos(p, index: 0, json: json, name: "id")
  let store: EKEventStore
  do {
    store = try await authorizedStoreForEvents()
  } catch let e as StoreAccessError {
    switch e {
    case .denied(let r), .restricted(let r):
      printError(code: "AUTH_DENIED", message: r, json: json, exitCode: ExitCode.authError.rawValue)
    }
  } catch {
    printError(code: "AUTH_DENIED", message: error.localizedDescription, json: json, exitCode: ExitCode.authError.rawValue)
  }

  guard let event = store.event(withIdentifier: id) else {
    printError(code: "NOT_FOUND", message: "Event not found with ID: \(id)", json: json, exitCode: ExitCode.notFound.rawValue)
  }

  do {
    try store.remove(event, span: .thisEvent)
  } catch {
    printError(code: "DELETE_FAILED", message: error.localizedDescription, json: json, exitCode: ExitCode.validationError.rawValue)
  }

  printSuccess(data: ["deleted": id], json: json) {
    print("✅ Event deleted: \(id)")
  }
}

func cmdSearch(_ p: Parsed) async {
  let json = flag(p, "json")
  let keyword = requiredPos(p, index: 0, json: json, name: "keyword")
  let store: EKEventStore
  do {
    store = try await authorizedStoreForEvents()
  } catch let e as StoreAccessError {
    switch e {
    case .denied(let r), .restricted(let r):
      printError(code: "AUTH_DENIED", message: r, json: json, exitCode: ExitCode.authError.rawValue)
    }
  } catch {
    printError(code: "AUTH_DENIED", message: error.localizedDescription, json: json, exitCode: ExitCode.authError.rawValue)
  }

  let cal = Calendar.current
  let fromDate = parseDate(opt(p, long: "from")) ?? cal.date(byAdding: .day, value: -30, to: Date())!
  let toDate = parseDate(opt(p, long: "to")) ?? cal.date(byAdding: .day, value: 30, to: Date())!
  let start = cal.startOfDay(for: fromDate)
  let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: toDate))!

  let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
  let all = store.events(matching: predicate)
  let kw = keyword.lowercased()
  let filtered = all.filter { event in
    (event.title?.lowercased().contains(kw) ?? false) || (event.notes?.lowercased().contains(kw) ?? false)
  }
  let limit = optInt(p, long: "limit") ?? 20
  let limited = Array(filtered.prefix(limit))

  let list = limited.map { EventOutput.from($0) }
  printSuccess(data: list, json: json) {
    print("🔍 Events matching \"\(keyword)\" (\(limited.count) results):\n")
    printEventsHuman(limited, dateDescription: "\(formatDateFull(fromDate)) to \(formatDateFull(toDate))")
  }
}

// Main entry point
let parsed = parseArgs()
Task {
  switch parsed.sub {
  case "list": await cmdList(parsed)
  case "add": await cmdAdd(parsed)
  case "update": await cmdUpdate(parsed)
  case "delete": await cmdDelete(parsed)
  case "search": await cmdSearch(parsed)
  default:
    fputs("Unknown subcommand: \(parsed.sub). Available: list/add/update/delete/search\n", stderr)
    exit(ExitCode.validationError.rawValue)
  }
  exit(ExitCode.success.rawValue)
}
RunLoop.main.run()

