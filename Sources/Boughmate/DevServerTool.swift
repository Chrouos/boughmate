import Foundation

/// What a row calls a server: "vite" for `node node_modules/.bin/vite --port 3000`, where "node" says
/// little. Arguments can hold secrets, so the only word taken from them is the script's file name, or the
/// module after Python's `-m`. What follows it is not even turned into text.
enum DevServerTool {
    /// A program that runs scripts, with what can stand between its name and the script.
    private struct Interpreter {
        /// The options of one letter whose next word is their value.
        let valueLetters: Set<Character>
        /// Those followed by code, also at the end of a group such as `-pe`. Then there is no script.
        let codeLetters: Set<Character>
        var commands: Set<String> = []
        var takesModule = false
    }

    private static let interpreters: [String: Interpreter] = [
        "node": Interpreter(valueLetters: ["r", "C"], codeLetters: ["e", "p"]),
        "bun": Interpreter(valueLetters: ["r"], codeLetters: ["e", "p"], commands: ["run", "x"]),
        "python": Interpreter(valueLetters: ["W", "X"], codeLetters: ["c"], takesModule: true),
        "ruby": Interpreter(valueLetters: ["I", "r", "C", "E"], codeLetters: ["e"])
    ]
    private static let codeOptions: Set<String> = ["--eval", "--print"]
    private static let valueOptions: Set<String> = [
        "--require", "--import", "--loader", "--experimental-loader", "--preload", "--conditions", "--define",
        "--env-file", "--env-file-if-exists", "--config", "--cwd", "--watch-path", "--title"
    ]
    /// A tool's own launcher is `vite.js`, so these say nothing more about it.
    private static let launcherExtensions: Set<String> = ["js", "cjs", "mjs"]
    private static let scriptExtensions = launcherExtensions.union(["ts", "cts", "mts", "jsx", "tsx", "py", "rb"])
    /// A script with one of these names could be any server, so its program says as much.
    private static let vagueNames: Set<String> = [
        "index", "main", "__main__", "server", "start-server", "serve", "app", "start", "run", "dev", "cli", "bin", "www"
    ]

    /// The tool, or the program itself when its arguments name none. `bytes` is what `KERN_PROCARGS2`
    /// returns, as `AgentMarks` describes it.
    static func name(program: String, processArguments bytes: [UInt8]) -> String {
        guard let interpreter = interpreter(named: program) else { return program }
        return tool(of: interpreter, arguments: arguments(bytes)) ?? program
    }

    private static func tool(of interpreter: Interpreter, arguments: some Sequence<String>) -> String? {
        var arguments = arguments.makeIterator()
        guard let title = arguments.next() else { return nil }
        // Next.js and Puma write a title, such as "next-server (v15.1.0)", over their arguments. What the
        // count still promises after it may belong to the environment.
        guard self.interpreter(named: (title as NSString).lastPathComponent) != nil else {
            return word(String(title.prefix { $0 != " " && $0 != ":" }))
        }
        var followsOption = false
        while let argument = arguments.next() {
            if interpreter.commands.contains(argument) { continue }
            guard argument.hasPrefix("-") else {
                // After an option that is not known here this may be its value, unless it is clearly a file.
                let isFile = argument.contains("/") || scriptExtensions.contains((argument as NSString).pathExtension)
                return isFile || !followsOption ? word(argument) : nil
            }
            followsOption = true
            if argument.hasPrefix("--") {
                if codeOptions.contains(argument) { return nil }
                if valueOptions.contains(argument) { _ = arguments.next() }
            } else if let first = argument.dropFirst().first, let last = argument.last {
                if interpreter.takesModule, last == "m" { return arguments.next().flatMap(word) }
                if !interpreter.codeLetters.isDisjoint(with: [first, last]) { return nil }
                if argument.count == 2, interpreter.valueLetters.contains(first) { _ = arguments.next() }
            }
        }
        return nil
    }

    /// The path of the program and zeros up to a whole word come before them. An empty argument counts: to
    /// skip it would take the first variable of the environment for the last argument.
    private static func arguments(_ bytes: [UInt8]) -> some Sequence<String> {
        let countSize = MemoryLayout<Int32>.size
        let count = bytes.count > countSize ? max(0, Int(bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })) : 0
        return bytes.dropFirst(countSize).drop { $0 != 0 }.drop { $0 == 0 }
            .split(separator: 0, maxSplits: count, omittingEmptySubsequences: false)
            .prefix(count).lazy.map { String(decoding: $0, as: UTF8.self) }
    }

    /// "Python" and "python3.13" are the same one.
    private static func interpreter(named name: String) -> Interpreter? {
        interpreters[name.lowercased().replacing(#/[\d.]+$/#, with: "")]
    }

    /// Nil for what could be any server, and for what does not look like the name of a file or a module.
    private static func word(_ argument: String) -> String? {
        // A variable of the environment has one.
        guard !argument.contains("=") else { return nil }
        let name = (argument as NSString).lastPathComponent, type = (name as NSString).pathExtension
        let stem = scriptExtensions.contains(type) ? (name as NSString).deletingPathExtension : name
        guard name.wholeMatch(of: #/[\w@][\w@.+-]{0,39}/#) != nil, !vagueNames.contains(stem.lowercased()) else { return nil }
        return launcherExtensions.contains(type) ? stem : name
    }
}
