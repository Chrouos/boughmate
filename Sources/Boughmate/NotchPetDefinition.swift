import Foundation

struct NotchPetDefinition: Decodable, Identifiable {
    struct Motion: Decodable {
        let label: String?
        let frameMilliseconds: Int?
        let frames: [[String]]
        let artworkBounds: CGRect
        /// Pixels drawn in at least half the frames: the pet's body, without effects such as
        /// sleeping "z"s that drift through only a few frames.
        let bodyBounds: CGRect

        func interval(for pose: NotchPetPose) -> TimeInterval {
            let defaultMilliseconds = switch pose {
            case .sleep, .walk: 320
            case .run, .mail: 160
            case .poke: 110
            }
            return Double(frameMilliseconds ?? defaultMilliseconds) / 1000
        }

        private enum CodingKeys: String, CodingKey { case label, frameMilliseconds, frames }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            label = try values.decodeIfPresent(String.self, forKey: .label)
            frameMilliseconds = try values.decodeIfPresent(Int.self, forKey: .frameMilliseconds)
            frames = try values.decode([[String]].self, forKey: .frames)
            var bounds = CGRect.null
            var counts: [Int: Int] = [:]
            for frame in frames {
                for (y, row) in frame.enumerated() {
                    for (x, pixel) in row.utf8.enumerated() where pixel == 35 {
                        bounds = bounds.union(CGRect(x: x, y: y, width: 1, height: 1))
                        counts[y << 16 | x, default: 0] += 1
                    }
                }
            }
            artworkBounds = bounds
            var body = CGRect.null
            for (key, count) in counts where count * 2 >= frames.count {
                body = body.union(CGRect(x: key & 0xFFFF, y: key >> 16, width: 1, height: 1))
            }
            bodyBounds = body.isNull ? bounds : body
        }
    }

    let version: Int
    let id: String
    let name: String
    let size: Int
    private let motions: [String: Motion]
    /// Union of every pose's drawn pixels, so all poses share one scale and anchor.
    let artworkBounds: CGRect

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decode(Int.self, forKey: .version)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        size = try values.decode(Int.self, forKey: .size)
        motions = try values.decode([String: Motion].self, forKey: .motions)
        artworkBounds = motions.values.reduce(CGRect.null) { $0.union($1.artworkBounds) }
        let validID = !id.isEmpty && id.utf8.count <= 64 && id.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }
        guard version == 1, validID, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              name.count <= 60, (8...32).contains(size),
              motions.keys.allSatisfy({ NotchPetPose(rawValue: $0) != nil }) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid pet metadata"))
        }
        for pose in NotchPetPose.allCases {
            if pose == .poke && motions[pose.rawValue] == nil { continue }
            guard let motion = motions[pose.rawValue], (1...16).contains(motion.frames.count),
                  (80...2000).contains(motion.frameMilliseconds ?? 160), (motion.label?.count ?? 0) <= 40,
                  motion.frames.allSatisfy({ frame in
                      frame.count == size && frame.allSatisfy { row in
                          row.utf8.count == size && row.utf8.allSatisfy { $0 == 35 || $0 == 46 }
                      }
                  }) else {
                throw DecodingError.dataCorruptedError(forKey: .motions, in: values,
                                                       debugDescription: "Invalid \(pose.rawValue) frames")
            }
        }
    }

    private enum CodingKeys: String, CodingKey { case version, id, name, size, motions }

    var poses: [NotchPetPose] { NotchPetPose.allCases.filter { motion($0) != nil } }

    func motion(_ pose: NotchPetPose) -> Motion? { motions[pose.rawValue] }

    func label(for pose: NotchPetPose) -> String { motion(pose)?.label ?? pose.title }
}

struct NotchPetCatalog {
    static let userDirectory = URL.applicationSupportDirectory.appending(path: "Boughmate/Pets", directoryHint: .isDirectory)

    let pets: [NotchPetDefinition]
    let rejectedFiles: [String]

    static func load(userDirectory: URL = userDirectory) -> NotchPetCatalog {
        let decoder = JSONDecoder()
        let bundled = Bundle.main.url(forResource: "Pets", withExtension: nil)
            ?? Bundle.main.executableURL?.deletingLastPathComponent().appending(path: "Pets", directoryHint: .isDirectory)
        var pets: [NotchPetDefinition] = []
        var ids: Set<String> = []
        var rejected: [String] = []
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
        for directory in [bundled, userDirectory].compactMap({ $0 }) {
            let files = (try? FileManager.default.contentsOfDirectory(at: directory,
                          includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)) ?? []
            for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
                where file.pathExtension.lowercased() == "json" {
                guard let values = try? file.resourceValues(forKeys: keys), values.isRegularFile == true,
                      let bytes = values.fileSize, bytes <= 160_000,
                      let data = try? Data(contentsOf: file), data.count <= 160_000,
                      let pet = try? decoder.decode(NotchPetDefinition.self, from: data),
                      ids.insert(pet.id).inserted else {
                    rejected.append(file.lastPathComponent)
                    continue
                }
                pets.append(pet)
            }
        }
        return NotchPetCatalog(pets: pets, rejectedFiles: rejected)
    }
}
