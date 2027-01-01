import Foundation
import Darwin
import MachO

/// Best-effort check for dylib injection tools (Frida, Cydia Substrate, SSL Killswitch,
/// libhooker and similar). None of these checks are unbeatable against a determined
/// reverse engineer who patches the binary itself, but they stop the common "drop a
/// dylib in and run" approach.
enum AntiTamper {
    private static let suspiciousNames = [
        "frida", "fridagadget", "cynject", "libcycript", "substrated",
        "substrateloader", "cydiasubstrate", "libhooker", "xposed",
        "sslkillswitch", "isnoop", "medusa", "parasite"
    ]

    /// Exits the process if something that looks like an injection or debugging
    /// toolkit is attached. Call early (app launch) and again periodically.
    static func checkAndExit() {
        if ProcessInfo.processInfo.environment["DYLD_INSERT_LIBRARIES"] != nil {
            terminate()
        }
        let count = _dyld_image_count()
        for i in 0..<count {
            guard let raw = _dyld_get_image_name(i) else { continue }
            let path = String(cString: raw).lowercased()
            if suspiciousNames.contains(where: { path.contains($0) }) {
                terminate()
            }
        }
        if isDebuggerAttached() {
            terminate()
        }
    }

    /// `sysctl` based debugger check (the P_TRACED flag), separate from the dylib scan
    /// above because a debugger can be attached without any extra library being loaded.
    private static func isDebuggerAttached() -> Bool {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        let result = sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0)
        return result == 0 && (info.kp_proc.p_flag & P_TRACED) != 0
    }

    private static func terminate() -> Never {
        exit(1)
    }
}
