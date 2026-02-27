import Foundation

enum AliyunImagePreset: String, CaseIterable, Identifiable {
    case width1200
    case width800
    case square600
    case quality85
    case quality70
    case webp85

    var id: String { rawValue }

    var title: String {
        switch self {
        case .width1200:
            return "限宽 1200"
        case .width800:
            return "限宽 800"
        case .square600:
            return "方形裁切 600x600"
        case .quality85:
            return "压缩质量 85"
        case .quality70:
            return "压缩质量 70"
        case .webp85:
            return "WebP 质量 85"
        }
    }

    var processValue: String {
        switch self {
        case .width1200:
            return "image/resize,m_lfit,w_1200"
        case .width800:
            return "image/resize,m_lfit,w_800"
        case .square600:
            return "image/resize,m_fill,w_600,h_600"
        case .quality85:
            return "image/quality,Q_85"
        case .quality70:
            return "image/quality,Q_70"
        case .webp85:
            return "image/format,webp/quality,Q_85"
        }
    }
}
