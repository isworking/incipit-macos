import SwiftUI
import IncipitFFI

// MARK: - Locations

/// A mounted library location. Persisted so the app reopens what the reader
/// was using, and so several libraries can coexist (local, S3, a git forge).
struct LibraryLocation: Codable, Identifiable, Hashable {
    var id: String { "\(uri)|\(configJson)" }

    var name: String
    var uri: String
    var configJson: String
}

@MainActor
final class LocationStore: ObservableObject {
    @Published private(set) var locations: [LibraryLocation] = []
    @Published var activeID: String?

    private let defaultsKey = "incipit.locations"
    private let activeKey = "incipit.activeLocation"

    init() {
        load()
    }

    var active: LibraryLocation? {
        guard let activeID else { return locations.first }

        return locations.first { $0.id == activeID } ?? locations.first
    }

    func load() {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([LibraryLocation].self, from: data)
        else {
            return
        }

        locations = decoded
        activeID = UserDefaults.standard.string(forKey: activeKey)

        if locations.isEmpty {
            locations = [LibraryLocation(
                name: "Local library",
                uri: "fs://",
                configJson: "{\"path\":\"\(LibraryStore.defaultLibraryPath)\"}"
            )]

            activeID = locations[0].id
            persist()
        }
    }

    func add(_ location: LibraryLocation) {
        if let index = locations.firstIndex(where: { $0.id == location.id }) {
            locations[index] = location
        } else {
            locations.append(location)
        }

        activeID = location.id
        persist()
    }

    func remove(_ location: LibraryLocation) {
        locations.removeAll { $0.id == location.id }

        if activeID == location.id {
            activeID = locations.first?.id
        }

        persist()
    }

    func setActive(_ location: LibraryLocation) {
        activeID = location.id
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(locations) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }

        UserDefaults.standard.set(activeID, forKey: activeKey)
    }
}

// MARK: - Add storage

/// Builds a location from a scheme plus the config fields its extension
/// declares, so a new backend needs no client change.
struct AddStorageView: View {
    @EnvironmentObject private var store: LibraryStore
    @EnvironmentObject private var locations: LocationStore
    @Environment(\.dismiss) private var dismiss

    @State private var scheme = "fs"
    @State private var values: [String: String] = [:]
    @State private var fields: [ConfigFieldRecord] = []
    @State private var name = ""
    @State private var error: String?
    @State private var path = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add a library location").font(.title3.weight(.semibold))

            Picker("Storage", selection: $scheme) {
                ForEach(store.schemes, id: \.self) { scheme in
                    Text(scheme).tag(scheme)
                }
            }
            .onChange(of: scheme) { _, newValue in
                loadFields(newValue)
            }

            if scheme == "fs" {
                HStack {
                    TextField("Folder", text: $path)
                    Button("Choose…") { chooseFolder() }
                }
            } else {
                ForEach(fields, id: \.name) { field in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(field.label).font(.callout)

                            if field.required {
                                Text("*").foregroundStyle(.red)
                            }
                        }

                        if field.kind == "bool" {
                            Toggle("", isOn: Binding(
                                get: { values[field.name, default: field.default ?? "false"] == "true" },
                                set: { values[field.name] = $0 ? "true" : "false" }
                            ))
                            .labelsHidden()
                        } else if field.secret {
                            SecureField(field.default ?? "", text: Binding(
                                get: { values[field.name] ?? "" },
                                set: { values[field.name] = $0 }
                            ))
                        } else {
                            TextField(field.default ?? "", text: Binding(
                                get: { values[field.name] ?? field.default ?? "" },
                                set: { values[field.name] = $0 }
                            ))
                        }

                        if !field.description.isEmpty {
                            Text(field.description)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            TextField("Display name (optional)", text: $name)

            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
            }

            Spacer()

            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                Button("Open") { open() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(minWidth: 480, minHeight: 380)
        .onAppear {
            loadFields(scheme)
        }
    }

    private func loadFields(_ scheme: String) {
        fields = (try? store.library?.storageFields(scheme: scheme)) ?? []

        for field in fields where values[field.name] == nil {
            if let value = field.default {
                values[field.name] = value
            }
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use folder"

        if panel.runModal() == .OK, let url = panel.url {
            path = url.path
        }
    }

    private func open() {
        var config: [String: String] = [:]

        if scheme == "fs" {
            guard !path.isEmpty else {
                error = "Choose a folder first."
                return
            }

            config["path"] = path
        } else {
            for field in fields where !(values[field.name] ?? field.default ?? "").isEmpty {
                config[field.name] = values[field.name] ?? field.default
            }

            if let missing = fields.first(where: {
                $0.required && (config[$0.name] ?? "").isEmpty
            }) {
                error = "\(missing.label) is required."
                return
            }
        }

        let json = (try? JSONSerialization.data(withJSONObject: config))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"

        let uri = scheme == "fs" ? "fs://" : "\(scheme)://"
        let label = name.isEmpty ? "\(scheme) library" : name
        let location = LibraryLocation(name: label, uri: uri, configJson: json)

        store.openLocation(location)
        locations.add(location)

        if store.library == nil {
            error = store.status
            return
        }

        dismiss()
    }
}

// MARK: - Location list

struct LocationsView: View {
    @EnvironmentObject private var store: LibraryStore
    @EnvironmentObject private var locations: LocationStore
    @Environment(\.dismiss) private var dismiss

    @State private var adding = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Library locations").font(.title3.weight(.semibold))

            List {
                ForEach(locations.locations) { location in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(location.name)
                            Text(location.uri)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if location.id == locations.active?.id {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                        }

                        Button("Remove") { locations.remove(location) }
                            .buttonStyle(.borderless)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        locations.setActive(location)
                        store.openLocation(location)
                    }
                }
            }

            HStack {
                Button("Add location…") { adding = true }
                Spacer()
                Button("Done") { dismiss() }
            }
        }
        .padding(20)
        .frame(minWidth: 560, minHeight: 420)
        .sheet(isPresented: $adding) {
            AddStorageView()
                .environmentObject(store)
                .environmentObject(locations)
        }
    }
}
