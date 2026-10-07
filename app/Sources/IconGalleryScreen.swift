import CoreDesignSystem
import SwiftUI

// A temporary screen of stage M0: every OrcaSlicer icon of the asset catalog,
// as Xcode draws the SVGs, in the light or the dark appearance. Launch with
// -OrcinusIconGallery light or -OrcinusIconGallery dark.

struct IconGalleryScreen: View {
    let dark: Bool
    private let columns = Array(repeating: GridItem(.fixed(28), spacing: 4), count: 12)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(OrcaIcon.names.count) OrcaSlicer icons, \(dark ? "dark" : "light")")
                .font(.footnote)
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(OrcaIcon.names, id: \.self) { name in
                    (OrcaIcon.image(name) ?? Image(systemName: "questionmark"))
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                }
            }
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(dark ? Color(red: 0.16, green: 0.16, blue: 0.18) : .white)
        .environment(\.colorScheme, dark ? .dark : .light)
    }
}
