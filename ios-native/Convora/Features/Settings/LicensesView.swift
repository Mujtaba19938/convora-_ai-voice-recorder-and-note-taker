import SwiftUI

/// The licences of the open-source code in the app.
struct LicensesView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: "Voice (Libraries.dev)").font(.outfit(17, .medium, relativeTo: .headline))
                Text(verbatim: Self.voiceGlow).font(.footnote).textSelection(.enabled)
                Text(verbatim: "PostHog").font(.outfit(17, .medium, relativeTo: .headline))
                Text(verbatim: Self.postHog).font(.footnote).textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        // The licences are in English, whatever the app's language.
        .environment(\.layoutDirection, .leftToRight)
        .navigationTitle(tr("licenses"))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// PostHog's licence and those of the code inside it.
    static let postHog = Bundle.main.url(forResource: "posthog_license", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

    static let voiceGlow = """
        MIT License

        Copyright (c) 2026 Jakub Antalik

        Permission is hereby granted, free of charge, to any person obtaining a copy
        of this software and associated documentation files (the "Software"), to deal
        in the Software without restriction, including without limitation the rights
        to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
        copies of the Software, and to permit persons to whom the Software is
        furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all
        copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
        IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
        FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
        AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
        LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
        OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
        SOFTWARE.
        """
}
