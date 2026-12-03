import Foundation
import Combine
import Darwin

/// Har bir protsessor yadrosining yuklamasini (0...100) o'qiydi.
/// Mach `host_processor_info` — ochiq API, jailbreak kerak emas.
final class CPUMonitor: ObservableObject {

    @Published private(set) var cores: [Double] = []
    @Published private(set) var average: Double = 0

    private struct Ticks {
        var user: UInt32
        var system: UInt32
        var idle: UInt32
        var nice: UInt32
    }

    private var previous: [Ticks] = []
    private var timer: Timer?

    func start() {
        stop()
        sample()
        // Birinchi yuklama tezroq ko'rinishi uchun qisqa kutish, so'ng har soniya
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.sample()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.sample()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func readTicks() -> [Ticks]? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0

        let result = host_processor_info(mach_host_self(),
                                         PROCESSOR_CPU_LOAD_INFO,
                                         &cpuCount,
                                         &info,
                                         &infoCount)
        guard result == KERN_SUCCESS, let info = info else { return nil }

        var out: [Ticks] = []
        let stride = Int(CPU_STATE_MAX)
        for i in 0..<Int(cpuCount) {
            let base = stride * i
            out.append(Ticks(
                user: UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]),
                system: UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]),
                idle: UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]),
                nice: UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])
            ))
        }

        let size = vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
        vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)), size)
        return out
    }

    private func sample() {
        guard let current = readTicks() else { return }
        defer { previous = current }
        guard previous.count == current.count, !current.isEmpty else { return }

        var values: [Double] = []
        for i in 0..<current.count {
            let u = Double(current[i].user &- previous[i].user)
            let s = Double(current[i].system &- previous[i].system)
            let n = Double(current[i].nice &- previous[i].nice)
            let idle = Double(current[i].idle &- previous[i].idle)
            let total = u + s + n + idle
            values.append(total > 0 ? min(100, max(0, (u + s + n) / total * 100)) : 0)
        }
        cores = values
        average = values.reduce(0, +) / Double(values.count)
    }

    deinit { stop() }
}
