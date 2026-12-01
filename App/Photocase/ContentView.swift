import PhotocaseCore
import SwiftUI

struct ContentView: View {
    var body: some View {
        ContentUnavailableView {
            Label("還沒有照片庫", systemImage: "photo.on.rectangle.angled")
        } description: {
            Text("版本 \(Photocase.version)")
        }
    }
}
