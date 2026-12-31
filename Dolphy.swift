
import SwiftUI

struct DolphyView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "waveform")
                    .font(.system(size: 60))
                    .foregroundStyle(.blue)

                Text("Dolphy")
                    .font(.largeTitle.bold())

                Text("欢迎使用 Dolphy！")
                    .font(.title3)
                    .foregroundStyle(.secondary)

                Spacer()

                Text("版本 6.0")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .navigationTitle("首页")
        }
    }
}

#Preview {
    DolphyView()
}
