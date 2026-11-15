import CoreImage
import Metal

/// Long-lived Metal device and Core Image context shared by preview rendering.
///
/// `CIContext`, `MTLDevice` and `MTLCommandQueue` are documented as thread-safe,
/// which is why this type can be `@unchecked Sendable`.
public final class RenderContext: @unchecked Sendable {
    public static let shared = RenderContext()

    public let device: any MTLDevice
    public let commandQueue: any MTLCommandQueue
    public let ciContext: CIContext

    /// Pipeline working space (ADR-007): linear extended sRGB, half float.
    public static let workingColorSpace = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!

    private init() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            preconditionFailure("FotoEditor requires a Metal-capable Mac (Apple Silicon).")
        }
        self.device = device
        self.commandQueue = queue
        self.ciContext = CIContext(
            mtlCommandQueue: queue,
            options: [
                .workingColorSpace: Self.workingColorSpace,
                .workingFormat: CIFormat.RGBAh,
                .name: "FotoEditor.preview",
            ]
        )
    }
}
