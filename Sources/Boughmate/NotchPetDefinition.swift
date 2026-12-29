import SwiftUI

struct NotchPetDefinition: Decodable, Identifiable {
    struct Motion: Decodable {
        let label: String?
        let frameMilliseconds: Int?
        let frames: [[String]]
        /// The same frames in colour, each pixel a letter of the pet's palette. `frames` stays the outline.
        let colors: [[String]]?
        let artworkBounds: CGRect
        /// Pixels drawn in at least half the frames: the pet's body, without effects such as
        /// sleeping "z"s that drift through only a few frames.
        let bodyBounds: CGRect

        func interval(for pose: NotchPetPose) -> TimeInterval {
            let defaultMilliseconds = switch pose {
            case .sleep, .idle, .walk: 320
            case .run, .mail: 160
            case .poke, .cheer: 110
            }
            return Double(frameMilliseconds ?? defaultMilliseconds) / 1000
        }

        /// Every frame once.
        func duration(for pose: NotchPetPose) -> TimeInterval { Double(frames.count) * interval(for: pose) }

        private enum CodingKeys: String, CodingKey { case label, frameMilliseconds, frames, colors }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            label = try values.decodeIfPresent(String.self, forKey: .label)
            frameMilliseconds = try values.decodeIfPresent(Int.self, forKey: .frameMilliseconds)
            frames = try values.decode([[String]].self, forKey: .frames)
            colors = try values.decodeIfPresent([[String]].self, forKey: .colors)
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
    /// The colours behind the letters in a motion's `colors`.
    let palette: [Character: Color]
    private let motions: [String: Motion]
    /// Union of every pose's drawn pixels, so all poses share one scale and anchor.
    let artworkBounds: CGRect

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decode(Int.self, forKey: .version)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        size = try values.decode(Int.self, forKey: .size)
        let hexes = try values.decodeIfPresent([String: String].self, forKey: .palette) ?? [:]
        palette = try hexes.reduce(into: [:]) { palette, entry in
            guard entry.key.utf8.count == 1, let letter = entry.key.first, letter.isLetter,
                  let color = Self.color(entry.value) else { throw NotchPetProblem.palette }
            palette[letter] = color
        }
        motions = try values.decode([String: Motion].self, forKey: .motions)
        artworkBounds = motions.values.reduce(CGRect.null) { $0.union($1.artworkBounds) }
        let validID = !id.isEmpty && id.utf8.count <= 64 && id.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }
        guard version == 1, validID, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              name.count <= 60, (8...32).contains(size),
              motions.keys.allSatisfy({ NotchPetPose(rawValue: $0) != nil }) else {
            throw NotchPetProblem.metadata
        }
        for pose in NotchPetPose.allCases {
            guard let motion = motions[pose.rawValue] else {
                if pose.isOptional { continue }
                throw NotchPetProblem.missingMotion(pose.rawValue)
            }
            guard (1...16).contains(motion.frames.count) else { throw NotchPetProblem.frameCount(pose.rawValue) }
            if let milliseconds = motion.frameMilliseconds, !(80...2000).contains(milliseconds) {
                throw NotchPetProblem.frameInterval(pose.rawValue, milliseconds)
            }
            guard (motion.label?.count ?? 0) <= 40 else { throw NotchPetProblem.labelLength(pose.rawValue) }
            guard motion.frames.allSatisfy({ frame in
                frame.count == size && frame.allSatisfy { row in
                    row.utf8.count == size && row.utf8.allSatisfy { $0 == 35 || $0 == 46 }
                }
            }) else { throw NotchPetProblem.grid(pose.rawValue, size) }
            guard let colors = motion.colors else { continue }
            guard colors.count == motion.frames.count, colors.allSatisfy({ frame in
                frame.count == size && frame.allSatisfy { row in
                    row.count == size && row.allSatisfy { $0 == "." || palette[$0] != nil }
                }
            }) else { throw NotchPetProblem.colors(pose.rawValue) }
        }
    }

    private enum CodingKeys: String, CodingKey { case version, id, name, size, palette, motions }

    /// Reads "#RRGGBB".
    private static func color(_ hex: String) -> Color? {
        guard hex.utf8.count == 7, hex.hasPrefix("#"), hex.dropFirst().allSatisfy(\.isHexDigit),
              let value = Int(hex.dropFirst(), radix: 16) else { return nil }
        return Color(red: Double(value >> 16) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    var poses: [NotchPetPose] { NotchPetPose.allCases.filter { motion($0) != nil } }

    func motion(_ pose: NotchPetPose) -> Motion? { motions[pose.rawValue] }

    func label(for pose: NotchPetPose) -> String { motion(pose)?.label ?? pose.title }
}

/// Why a pet file was not loaded, worded so its author can fix the file.
enum NotchPetProblem: Error, Equatable {
    case tooLarge, unreadable, metadata, duplicateID, palette
    case missingMotion(String)
    case frameCount(String)
    case frameInterval(String, Int)
    case labelLength(String)
    case grid(String, Int)
    case colors(String)

    func message(in language: SettingsLanguage) -> String {
        switch self {
        case .tooLarge: language.text("檔案超過 160 KB")
        case .unreadable: language.text("不是有效的 JSON，或缺少必要欄位")
        case .metadata: language.text("version、id、name 或 size 不符合規格")
        case .duplicateID: language.text("id 與先載入的角色重複")
        case .palette: language.text("palette 每個顏色需為一個英文字母對應 #RRGGBB")
        case .colors(let pose): language.format("%@ 動作的 colors 需和 frames 一樣大，並只用 palette 裡的字母", pose)
        case .missingMotion(let pose): language.format("缺少 %@ 動作", pose)
        case .frameCount(let pose): language.format("%@ 動作需有 1 到 16 格", pose)
        case .frameInterval(let pose, let milliseconds):
            language.format("%@ 動作的 frameMilliseconds 需介於 80 到 2000（目前 %@）", pose, "\(milliseconds)")
        case .labelLength(let pose): language.format("%@ 動作的名稱最多 40 字", pose)
        case .grid(let pose, let size):
            language.format("%@ 動作每格需為 %@ 行、每行 %@ 個 # 或 .", pose, "\(size)", "\(size)")
        }
    }
}

struct NotchPetCatalog {
    static let userDirectory = URL.applicationSupportDirectory.appending(path: "Boughmate/Pets", directoryHint: .isDirectory)

    let pets: [NotchPetDefinition]
    let rejectedFiles: [String]
    /// Why each rejected file was skipped, keyed by file name.
    var problems: [String: NotchPetProblem] = [:]

    /// The built-in pets. A source build (`run.sh`, running from `.build/`) reads the repository's
    /// `Resources/Pets` directly, so Reload shows edits to a built-in pet without rebuilding.
    static var bundledDirectory: URL? {
        if !Bundle.main.isApp, let folder = Bundle.main.executableURL?.deletingLastPathComponent() {
            let source = folder.deletingLastPathComponent().appending(path: "Resources/Pets", directoryHint: .isDirectory)
            if FileManager.default.fileExists(atPath: source.path) { return source }
        }
        return Bundle.main.url(forResource: "Pets", withExtension: nil)
            ?? Bundle.main.executableURL?.deletingLastPathComponent().appending(path: "Pets", directoryHint: .isDirectory)
    }

    /// Checks a pet file and copies it into the pets folder as `<id>.json`, replacing an earlier
    /// copy of the same pet. A built-in pet's id is refused, since the built-in one would win.
    @discardableResult
    static func install(_ file: URL, into directory: URL = userDirectory) throws -> NotchPetDefinition {
        guard file.pathExtension.lowercased() == "json" else { throw NotchPetProblem.unreadable }
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard size <= 160_000, let data = try? Data(contentsOf: file) else {
            throw size > 160_000 ? NotchPetProblem.tooLarge : NotchPetProblem.unreadable
        }
        guard data.count <= 160_000 else { throw NotchPetProblem.tooLarge }
        let pet: NotchPetDefinition
        do {
            pet = try JSONDecoder().decode(NotchPetDefinition.self, from: data)
        } catch let problem as NotchPetProblem {
            throw problem
        } catch {
            throw NotchPetProblem.unreadable
        }
        guard !load(userDirectory: directory, onlyBundled: true).pets.contains(where: { $0.id == pet.id })
        else { throw NotchPetProblem.duplicateID }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Another file holding the same pet would load first and hide this one.
        let decoder = JSONDecoder()
        for other in (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
            where other.pathExtension.lowercased() == "json" && other.lastPathComponent != "\(pet.id).json" {
            if let data = try? Data(contentsOf: other), (try? decoder.decode(NotchPetDefinition.self, from: data))?.id == pet.id {
                try FileManager.default.removeItem(at: other)
            }
        }
        try data.write(to: directory.appending(path: "\(pet.id).json"), options: .atomic)
        return pet
    }

    static func load(userDirectory: URL = userDirectory) -> NotchPetCatalog {
        load(userDirectory: userDirectory, onlyBundled: false)
    }

    private static func load(userDirectory: URL, onlyBundled: Bool) -> NotchPetCatalog {
        let decoder = JSONDecoder()
        let bundled = bundledDirectory
        var pets: [NotchPetDefinition] = []
        var ids: Set<String> = []
        var rejected: [String] = []
        var problems: [String: NotchPetProblem] = [:]
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
        for directory in (onlyBundled ? [bundled] : [bundled, userDirectory]).compactMap({ $0 }) {
            let files = (try? FileManager.default.contentsOfDirectory(at: directory,
                          includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)) ?? []
            for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
                where file.pathExtension.lowercased() == "json" {
                guard let values = try? file.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
                do {
                    guard let bytes = values.fileSize, bytes <= 160_000 else { throw NotchPetProblem.tooLarge }
                    guard let data = try? Data(contentsOf: file) else { throw NotchPetProblem.unreadable }
                    guard data.count <= 160_000 else { throw NotchPetProblem.tooLarge }
                    let pet: NotchPetDefinition
                    do {
                        pet = try decoder.decode(NotchPetDefinition.self, from: data)
                    } catch let problem as NotchPetProblem {
                        throw problem
                    } catch {
                        throw NotchPetProblem.unreadable
                    }
                    guard ids.insert(pet.id).inserted else { throw NotchPetProblem.duplicateID }
                    pets.append(pet)
                } catch {
                    rejected.append(file.lastPathComponent)
                    problems[file.lastPathComponent] = error as? NotchPetProblem ?? .unreadable
                }
            }
        }
        return NotchPetCatalog(pets: pets, rejectedFiles: rejected, problems: problems)
    }
}
