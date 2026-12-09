import CoreImage
import Foundation
import os

/// Compiles the `[[stitchable]]` Core Image kernels in `Shaders/*.metal` at runtime
/// (ADR-008: no Metal toolchain needed at build time, works with `swift test`).
///
/// Compilation takes a few hundred milliseconds, so the app calls `warmUp()` at launch.
/// Kernel compile errors surface in `RenderEngineTests`.
public enum KernelLibrary {
    static let logger = Logger(subsystem: "com.fotoeditor.app", category: "RenderEngine")

    /// All kernels by function name. Compiled once, thread-safe (static let).
    private static let kernels: [String: CIKernel] = {
        let signposter = OSSignposter(logger: logger)
        let state = signposter.beginInterval("kernels.compile")
        defer { signposter.endInterval("kernels.compile", state) }

        guard let directory = Bundle.module.url(forResource: "Shaders", withExtension: nil),
            let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        else {
            logger.fault("Shaders directory missing from RenderEngine bundle")
            return [:]
        }

        var result: [String: CIKernel] = [:]
        for file in files where file.pathExtension == "metal" {
            do {
                let source = try String(contentsOf: file, encoding: .utf8)
                for kernel in try CIKernel.kernels(withMetalString: source) {
                    result[kernel.name] = kernel
                }
            } catch {
                logger.fault(
                    "Compiling \(file.lastPathComponent, privacy: .public) failed: \(String(describing: error), privacy: .public)"
                )
            }
        }
        return result
    }()

    /// Compiles all kernels in the background so the first render doesn't stall.
    public static func warmUp() async {
        await Task.detached(priority: .utility) { _ = kernels.count }.value
    }

    /// Names of all successfully compiled kernels.
    public static var availableKernelNames: Set<String> { Set(kernels.keys) }

    static func colorKernel(named name: String) -> CIColorKernel? {
        kernels[name] as? CIColorKernel
    }

    /// General kernels that read other images through samplers (e.g. lookup tables).
    static func generalKernel(named name: String) -> CIKernel? {
        guard let kernel = kernels[name], !(kernel is CIColorKernel), !(kernel is CIWarpKernel) else { return nil }
        return kernel
    }
}
