import SwiftUI

/// A drop-in SwiftUI field for ModMyIPA's EditAppInfoView.
/// Add `AppStoreBundleLinkField(bundleID: $ipafile.app_bundle)` directly
/// above the existing Bundle ID TextField.
struct AppStoreBundleLinkField: View {
    @Binding private var bundleID: String

    @State private var appStoreURL = ""
    @State private var pendingLookup: DispatchWorkItem?
    @State private var requestToken = UUID()
    @State private var isLoading = false
    @State private var statusMessage: String?
    @State private var statusIsError = false

    init(bundleID: Binding<String>) {
        self._bundleID = bundleID
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Ссылка на приложение в App Store", text: $appStoreURL)
                .keyboardType(.URL)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .onChange(of: appStoreURL, perform: scheduleLookup)

            if isLoading {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Получаю Bundle ID…")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }

            if let statusMessage = statusMessage {
                Text(statusMessage)
                    .font(.footnote)
                    .foregroundColor(statusIsError ? .red : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onDisappear {
            pendingLookup?.cancel()
        }
    }

    private func scheduleLookup(for newValue: String) {
        pendingLookup?.cancel()

        let token = UUID()
        requestToken = token
        isLoading = false
        statusMessage = nil
        statusIsError = false

        // The debounce lets the user paste a complete link or finish typing
        // without firing a network request for every digit in the App Store ID.
        guard AppStoreBundleLookup.appID(from: newValue) != nil else { return }

        let workItem = DispatchWorkItem {
            guard requestToken == token else { return }
            isLoading = true

            AppStoreBundleLookup.fetchBundleID(from: newValue) { result in
                DispatchQueue.main.async {
                    // Ignore a response for an older URL if the field changed.
                    guard requestToken == token else { return }
                    isLoading = false

                    switch result {
                    case .success(let fetchedBundleID):
                        bundleID = fetchedBundleID
                        statusIsError = false
                        statusMessage = "Bundle ID подставлен: \(fetchedBundleID)"
                    case .failure(let error):
                        statusIsError = true
                        statusMessage = error.localizedDescription
                    }
                }
            }
        }

        pendingLookup = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: workItem)
    }
}
