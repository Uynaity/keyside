import CoreGraphics
import Foundation

/// 系统自带简体双拼的特征，除输入法 ID 外都是实测值。macOS 更新后识别或定位不准时，先核对这里。
enum SystemIME {
    static let shuangpinID = "com.apple.inputmethod.SCIM.Shuangpin"

    /// 用户在系统设置里选的双拼布局编号；没改过时为 nil
    static var shuangpinLayout: Int? {
        let domain = "com.apple.inputmethod.CoreChineseEngineFramework" as CFString
        CFPreferencesAppSynchronize(domain)   // 由系统设置写入，不同步会读到缓存的旧值
        return CFPreferencesCopyAppValue("shuangpinLayout" as CFString, domain) as? Int
    }

    /// 候选词窗口的层级和尺寸范围。展开后更高，所以放宽高度。
    static let candidateLayer = 20
    static let candidateWidths: ClosedRange<CGFloat> = 100...900
    static let candidateHeights: ClosedRange<CGFloat> = 20...400
    /// 候选词窗口收起时的尺寸
    static let candidateSize = CGSize(width: 397, height: 28)
    /// 候选词窗口与光标行的间距
    static let candidateGap: CGFloat = 6
}
