import SwiftUI
import WebRTC

struct VideoRendererView: UIViewRepresentable {
    @Environment(VideoStreamingService.self) private var videoStreamingService

    func makeUIView(context: Context) -> RTCMTLVideoView {
        let view = RTCMTLVideoView(frame: .zero)
        view.videoContentMode = .scaleAspectFill
        view.clipsToBounds = true
        context.coordinator.videoService = videoStreamingService
        videoStreamingService.attachRenderer(view)
        return view
    }

    func updateUIView(_ uiView: RTCMTLVideoView, context: Context) {
        if context.coordinator.videoService !== videoStreamingService {
            context.coordinator.videoService?.detachRenderer(uiView)
            context.coordinator.videoService = videoStreamingService
            videoStreamingService.attachRenderer(uiView)
        }
    }

    static func dismantleUIView(_ uiView: RTCMTLVideoView, coordinator: Coordinator) {
        coordinator.videoService?.detachRenderer(uiView)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator {
        weak var videoService: VideoStreamingService?
    }
}
