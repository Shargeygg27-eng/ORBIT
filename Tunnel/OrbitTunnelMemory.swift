import Darwin

/// Physical footprint of this extension process, not the host application's heap.
enum OrbitTunnelMemory {
    static func read() -> (bytes: UInt64?, error: String?) {
        var info = task_vm_info_data_t()
        let capacity = MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        // task_vm_info is zero-initialized. An unavailable field remains zero.
        guard result == KERN_SUCCESS else { return (nil, "task_info: \(result)") }
        guard info.phys_footprint > 0 else { return (nil, "phys_footprint недоступен") }
        return (UInt64(info.phys_footprint), nil)
    }
}
