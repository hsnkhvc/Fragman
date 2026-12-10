import Foundation
import Observation

/// Projeleri cihazda (Documents/Projects) saklar.
@Observable
final class ProjectStore {
    private(set) var projects: [TrailerProject] = []

    private var indexURL: URL { ProjectPaths.root.appendingPathComponent("projects.json") }

    init() {
        load()
    }

    func save(_ project: TrailerProject) {
        if let index = projects.firstIndex(where: { $0.id == project.id }) {
            projects[index] = project
        } else {
            projects.insert(project, at: 0)
        }
        projects.sort { $0.createdAt > $1.createdAt }
        persist()
    }

    func delete(_ project: TrailerProject) {
        projects.removeAll { $0.id == project.id }
        try? FileManager.default.removeItem(at: ProjectPaths.directory(project.id))
        persist()
    }

    func contains(_ id: UUID) -> Bool {
        projects.contains { $0.id == id }
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([TrailerProject].self, from: data) else { return }
        projects = decoded
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(at: ProjectPaths.root, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(projects)
            try data.write(to: indexURL, options: .atomic)
        } catch {
            print("Projeler kaydedilemedi: \(error)")
        }
    }
}
