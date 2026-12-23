#if canImport(Darwin)
import Darwin
#endif

/// If the app closes itself in the middle of a test, the log says where. Xcode only tells that it starts again («Restarting after unexpected exit»),
/// and the Mac's own report of it may come when nobody is looking any more.
enum LastWords {
    static func listen() { _ = listening }

    private static let listening: Void = {
        #if canImport(Darwin)
        for number in [SIGTRAP, SIGILL, SIGSEGV, SIGBUS, SIGFPE, SIGABRT] {
            signal(number) { number in
                // Nothing here that asks for memory: whoever was asking for it may be the one that has fallen.
                withUnsafeTemporaryAllocation(of: UnsafeMutableRawPointer?.self, capacity: 120) { frames in
                    let title: StaticString = "\n== Por qué se ha cerrado: qué hacía el hilo que ha caído ==\n"
                    write(STDERR_FILENO, title.utf8Start, title.utf8CodeUnitCount)
                    backtrace_symbols_fd(frames.baseAddress!, backtrace(frames.baseAddress!, 120), STDERR_FILENO)
                    let end: StaticString = "== Hasta aquí ==\n"
                    write(STDERR_FILENO, end.utf8Start, end.utf8CodeUnitCount)
                }
                // It falls again where it fell, and this time for good: the Mac writes its report as always.
                signal(number, SIG_DFL)
            }
        }
        #endif
    }()
}
