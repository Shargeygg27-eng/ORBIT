import Darwin

/// Physical footprint of this extension process, not the host application's heap.
enum OrbitTunnelMemory {
    static func footprint() -> UInt64? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS, Int(count) * MemoryLayout<integer_t>.size >= (MemoryLayout<task_vm_info_data_t>.offset(of: \.phys_footprint) ?? MemoryLayout<task_vm_info_data_t>.size) + MemoryLayout<UInt64>.size, info.phys_footprint > 0 else { return nil }
        return UInt64(info.phys_footprint)
    }
}
