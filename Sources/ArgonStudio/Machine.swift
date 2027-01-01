import IOKit
import Metal
import SwiftUI

struct ToolPathsPanel: View {
  @State var refresh = 0
  @State var warning = ""
  @EnvironmentObject var s: Studio
  func choose(_ tool: LocalTool) {
    let picker = NSOpenPanel()
    picker.title = "Choose the trusted " + tool.rawValue + " executable"
    picker.treatsFilePackagesAsDirectories = true
    guard picker.runModal() == .OK, let file = picker.url else { return }
    guard LocalTool.usable(file.path) else {
      warning = "Select an executable file."
      return
    }
    let confirm = NSAlert()
    confirm.messageText = "Use this program for \(tool.rawValue)?"
    confirm.informativeText =
      file.path
      + "\n\nThe selected binary will run with your permissions. Only choose software you trust."
    confirm.addButton(withTitle: "Use this executable")
    confirm.addButton(withTitle: "Cancel")
    guard confirm.runModal() == .alertFirstButtonReturn else { return }
    UserDefaults.standard.set(file.path, forKey: tool.key)
    refresh += 1
    warning = ""
    if tool == .codex { s.refreshKeys() }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Local tools").font(.headline)
      Text("FFmpeg and FFprobe handle media. Other tools are optional. Paths stay on this Mac.")
        .foregroundStyle(Color.muted)
      ForEach(LocalTool.allCases) { tool in
        HStack {
          Image(systemName: tool.detected != nil ? "checkmark.circle" : "questionmark.circle")
            .foregroundStyle(tool.detected != nil ? Color.minty : Color.muted)
          Text(tool.rawValue).bold().frame(width: 74, alignment: .leading)
          Text(tool.detected ?? tool.custom ?? "Not installed").truncationMode(.middle).lineLimit(1)
            .help(tool.path).foregroundStyle(Color.muted).textSelection(.enabled)
          Spacer()
          Button("Locate…") { choose(tool) }
          Button("Reset") {
            UserDefaults.standard.removeObject(forKey: tool.key)
            refresh += 1
            if tool == .codex { s.refreshKeys() }
          }.disabled(tool.custom == nil)
        }
      }.id(refresh).disabled(s.busy || s.rendering != nil)
      if !warning.isEmpty { Text(warning).foregroundStyle(.orange) }
    }
  }
}

struct MachineSample {
  var stamp = ProcessInfo.processInfo.systemUptime
  var load = 0.0
  var memory: Int64 = 0, free: Int64 = 0
  var gpu = "Unavailable"
  var percent: Double?
  init() {
    var r = rusage()
    if getrusage(RUSAGE_SELF, &r) == 0 {
      load =
        Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(
          r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6
    }
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(
      MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.stride)
    let cap = Int(count)
    let code = withUnsafeMutablePointer(to: &info) { ptr in
      ptr.withMemoryRebound(to: integer_t.self, capacity: cap) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    if code == KERN_SUCCESS { memory = Int64(info.phys_footprint) }
    let fs = try? fm.attributesOfFileSystem(forPath: fm.homeDirectoryForCurrentUser.path)
    if let value = fs?[.systemFreeSize] as? NSNumber { free = value.int64Value }
    if let device = MTLCreateSystemDefaultDevice() {
      gpu = device.name
      percent = Self.gpuLoad()
    }
  }
  static func gpuLoad() -> Double? {
    guard let matched = IOServiceMatching("IOAccelerator") else { return nil }
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, matched, &iterator) == KERN_SUCCESS
    else { return nil }
    defer { IOObjectRelease(iterator) }
    var maxValue: Double?
    while true {
      let item = IOIteratorNext(iterator)
      if item == 0 { break }
      defer { IOObjectRelease(item) }
      guard
        let dict = IORegistryEntryCreateCFProperty(
          item, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
          as? [String: Any],
        let pct = (dict["Device Utilization %"] as? NSNumber)?.doubleValue, (0...100).contains(pct)
      else { continue }
      maxValue = max(maxValue ?? 0, pct)
    }
    return maxValue
  }
}
struct MachinePanel: View {
  @State var sample = MachineSample()
  @State var cpu: Double?
  func stat(_ name: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(name).kicker()
      Text(value).font(.system(size: 16, weight: .medium)).monospacedDigit().lineLimit(1)
        .minimumScaleFactor(0.64)
    }.frame(maxWidth: .infinity, alignment: .leading).card(13)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        stat("App CPU", cpu.map { String(format: "%.1f%%", $0) } ?? "Sampling…")
        stat(
          "App memory", ByteCountFormatter.string(fromByteCount: sample.memory, countStyle: .memory)
        )
        stat("GPU", sample.percent.map { String(format: "%.0f%%", $0) } ?? "No reading")
        stat(
          "Free storage", ByteCountFormatter.string(fromByteCount: sample.free, countStyle: .file))
      }
      Text(
        "\(sample.gpu) · \(ProcessInfo.processInfo.activeProcessorCount) cores · \(ProcessInfo.processInfo.physicalMemory/1_073_741_824) GB RAM"
      ).font(.caption)
      Text(
        "App figures exclude external processes. One busy core counts as 100%. GPU activity is system-wide when the driver reports it."
      ).foregroundStyle(Color.muted).font(.caption)
    }.task {
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(1)) } catch { return }
        let next = MachineSample()
        if next.stamp > sample.stamp {
          cpu = max(0, 100 * (next.load - sample.load) / (next.stamp - sample.stamp))
        }
        sample = next
      }
    }
  }
}
