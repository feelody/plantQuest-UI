import SwiftUI

struct V6RevisitPathIllustration: View {
    let scale: CGFloat
    var body: some View {
        ZStack(alignment: .topLeading) {
            Image("V6RevisitGuidePath").resizable().scaledToFit()
                .frame(width: 357.94 * scale, height: 317.54 * scale)
                .offset(x: 22.14 * scale).accessibilityHidden(true)
            Text("找到同一株").font(.system(size: 14 * scale, weight: .bold))
                .frame(width: 140 * scale, alignment: .leading).offset(x: 174 * scale, y: 54 * scale)
            VStack(alignment: .leading, spacing: 3) {
                Text("对照上次拍").font(.system(size: 14 * scale, weight: .bold))
                Text("同一部位，相近角度").font(.system(size: 10 * scale)).foregroundStyle(V6ProfileStyle.muted)
            }.frame(width: 107 * scale, alignment: .leading).offset(x: 280 * scale, y: 160 * scale)
            Text("记下新发现").font(.system(size: 14 * scale, weight: .bold))
                .frame(width: 156 * scale, alignment: .leading).offset(x: 217 * scale, y: 260 * scale)
        }.frame(width: 393 * scale, height: 317.54 * scale, alignment: .topLeading)
            .allowsHitTesting(false)
    }

}
