import CoreImage
import DesignSystem
import EditModel
import Foundation
import Observation
import RenderEngine

/// Histogram of the open photo and the clipping overlay (`J`) (PRODUCT_SPEC.md §9,
/// ARCHITECTURE.md §4.5).
@MainActor
@Observable
public final class HistogramState {
    /// Latest histogram of what the canvas shows (edited photo, or the original while `\` is held).
    public internal(set) var histogram: Histogram?
    /// Clipped highlights and shadows are colored on the canvas.
    public var isShowingClipping = false

    /// Recipe and source the running or last computation used.
    @ObservationIgnored var input: Input?
    @ObservationIgnored var task: Task<Void, Never>?
    /// The input changed while a computation was running: compute again when it ends.
    @ObservationIgnored var isStale = false
    /// `source.image` scaled to `Histogram.maximumSide`, per source.
    @ObservationIgnored var smallSource: (source: ObjectIdentifier, image: CIImage)?

    struct Input: Equatable {
        var source: ObjectIdentifier
        var recipe: EditRecipe
        var isShowingOriginal: Bool
        /// Finished Vision masks change the edited photo without changing the recipe.
        var maskRevision: Int
    }

    /// At most this many histograms per second while a slider is dragged (ARCHITECTURE.md §4.5).
    static let maximumRate = 15.0
}

extension EditorSession {
    /// What the histogram is computed from; views call `updateHistogram()` when it changes.
    var histogramInput: HistogramState.Input? {
        guard let source else { return nil }
        return HistogramState.Input(
            source: ObjectIdentifier(source.image), recipe: recipe, isShowingOriginal: isShowingOriginal,
            maskRevision: maskEditing.segmentationRevision)
    }

    /// Starts computing the histogram for the current photo and edit, off the main actor.
    /// While one is computed, further calls only mark it stale: when it finishes, the newest
    /// state is computed next (at most `HistogramState.maximumRate` per second), so a slider drag
    /// shows a live histogram without queueing up work.
    public func updateHistogram() {
        let state = histogramState
        guard let input = histogramInput, input != state.input else { return }
        guard state.task == nil else {
            state.isStale = true
            return
        }
        state.input = input
        guard let image = histogramImage() else { return }
        let started = ContinuousClock.now
        state.task = Task { [weak self, state] in
            let histogram = await Task.detached(priority: .userInitiated) {
                Histogram.compute(of: image, context: RenderContext.shared.ciContext)
            }.value
            let interval = Duration.seconds(1 / HistogramState.maximumRate)
            let elapsed = ContinuousClock.now - started
            if elapsed < interval { try? await Task.sleep(for: interval - elapsed) }
            state.histogram = histogram
            state.task = nil
            if state.isStale {
                state.isStale = false
                self?.updateHistogram()
            }
        }
    }

    /// The image the histogram counts: the edit applied to a small copy of the source, cropped
    /// like the canvas outside the crop tool. Building the graph is cheap; it is rendered off the
    /// main actor.
    private func histogramImage() -> CIImage? {
        guard let source else { return nil }
        let id = ObjectIdentifier(source.image)
        let small: CIImage
        if let cached = histogramState.smallSource, cached.source == id {
            small = cached.image
        } else {
            let extent = source.image.extent
            let scale = min(1, Histogram.maximumSide / max(extent.width, extent.height, 1))
            small = source.image
                .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
                .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                .samplingLinear()
                .insertingIntermediate(cache: true)
            histogramState.smallSource = (id, small)
        }
        guard !isShowingOriginal else { return small }
        let scale = source.originalPixelSize.width > 0 ? small.extent.width / source.originalPixelSize.width : 1
        return pipeline.apply(recipe, to: small, includeCrop: true, renderScale: scale)
    }

    /// `J`: colors clipped highlights and shadows on the canvas.
    public func toggleClippingOverlay() {
        histogramState.isShowingClipping.toggle()
    }

    /// The canvas image with clipped areas colored, while the overlay is on.
    func clippingOverlay(on image: CIImage) -> CIImage {
        guard histogramState.isShowingClipping else { return image }
        return ClippingOverlay.apply(to: image, highlightColor: .clipHighlights, shadowColor: .clipShadows)
    }
}

extension Histogram {
    /// Bin heights for `HistogramView`, scaled so the tallest bin fills the plot. The two end
    /// bins are left out of the scaling: a large clipped area would otherwise flatten the rest.
    func bins() -> HistogramView.Bins {
        let inner = 1..<(Histogram.binCount - 1)
        let peak = Double(max([red, green, blue, luminance].map { $0[inner].max() ?? 0 }.max() ?? 0, 1))
        func scaled(_ counts: [Int]) -> [Double] { counts.map { min(Double($0) / peak, 1) } }
        return HistogramView.Bins(
            red: scaled(red), green: scaled(green), blue: scaled(blue), luminance: scaled(luminance))
    }
}
