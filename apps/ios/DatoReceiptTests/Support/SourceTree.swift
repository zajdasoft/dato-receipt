import Foundation

/// The checked-out Swift sources, read from the simulator through `#filePath`,
/// so tests can check rules about the code itself.
enum SourceTree {
  /// `apps/ios`: the nearest folder above this file that holds `project.yml`.
  static var root: URL? {
    var folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    while folder.path != "/" {
      if FileManager.default.fileExists(atPath: folder.appendingPathComponent("project.yml").path) {
        return folder
      }
      folder.deleteLastPathComponent()
    }
    return nil
  }

  /// Every `.swift` file under `apps/ios/<folder>`, as paths relative to that folder.
  static func swiftFiles(in folder: String) -> [String] {
    guard let base = root?.appendingPathComponent(folder) else {
      return []
    }
    let enumerator = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil)
    var files: [String] = []
    while let url = enumerator?.nextObject() as? URL {
      if url.pathExtension == "swift" {
        files.append(String(url.path.dropFirst(base.path.count + 1)))
      }
    }
    return files.sorted()
  }

  static func contents(of file: String, in folder: String) throws -> String {
    guard let url = root?.appendingPathComponent(folder).appendingPathComponent(file) else {
      return ""
    }
    return try String(contentsOf: url, encoding: .utf8)
  }
}
