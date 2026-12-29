import Foundation

internal struct CLIOptions {
    internal let json: Bool
    internal let invalid: Bool
    internal let arguments: [String]
    internal let values: [String: String]
    internal let bools: Set<String>

    internal var positionalArgs: [String] {
        Array(arguments.dropFirst())
    }

    internal static func parse(
        _ raw: [String],
        valueFlags: Set<String>,
        booleanFlags: Set<String>,
        allowNegativeNumberPositionals: Bool = false
    ) -> CLIOptions {
        let json = raw.prefix(while: { $0 != "--" }).contains("--json")
        var invalid = false
        var positionals: [String] = []
        var values: [String: String] = [:]
        var bools: Set<String> = []
        var seenDoubleDash = false
        var index = 0

        while index < raw.count {
            let token = raw[index]
            if seenDoubleDash {
                positionals.append(token)
                index += 1
                continue
            }
            if token == "--json" {
                index += 1
                continue
            }
            if token == "--" {
                seenDoubleDash = true
                index += 1
                continue
            }
            if token.hasPrefix("--") {
                let flag = String(token.dropFirst(2))
                if let equals = flag.firstIndex(of: "=") {
                    let name = String(flag[..<equals])
                    let value = String(flag[flag.index(after: equals)...])
                    if valueFlags.contains(name), values[name] == nil {
                        values[name] = value
                    } else {
                        invalid = true
                    }
                } else if booleanFlags.contains(flag), !bools.contains(flag) {
                    bools.insert(flag)
                } else if valueFlags.contains(flag) {
                    guard index + 1 < raw.count else {
                        invalid = true
                        index += 1
                        continue
                    }
                    index += 1
                    if values[flag] == nil {
                        values[flag] = raw[index]
                    } else {
                        invalid = true
                    }
                } else {
                    invalid = true
                }
            } else if token.hasPrefix("-") {
                if allowNegativeNumberPositionals {
                    positionals.append(token)
                } else {
                    invalid = true
                }
            } else {
                positionals.append(token)
            }
            index += 1
        }

        return CLIOptions(
            json: json, invalid: invalid, arguments: positionals,
            values: values, bools: bools
        )
    }

    internal func value(_ name: String) -> String? {
        values[name]
    }

    internal func hasBool(_ name: String) -> Bool {
        bools.contains(name)
    }

    internal func write<T: Encodable>(_ value: T, text: @autoclosure () -> String) throws {
        try Self.writeStatic(json: json, value: value, text: text())
    }

    internal func fail(_ code: String, _ message: String, exitCode: Int32) -> Never {
        Self.writeError(json: json, code: code, message: message, exitCode: exitCode)
    }

    internal func usageError() -> Never {
        fail("usage", "命令或参数错误，请运行 lovelife --help。", exitCode: 2)
    }

    internal static func writeStatic<T: Encodable>(json: Bool, value: T, text: String) throws {
        if json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(value)
            print(String(decoding: data, as: UTF8.self))
        } else {
            print(text)
        }
    }

    internal static func writeError(
        json: Bool, code: String, message: String, exitCode: Int32
    ) -> Never {
        var output = Data(message.utf8)
        if json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            if let encoded = try? encoder.encode(["error": code, "message": message]) {
                output = encoded
            }
        }
        output.append(0x0A)
        FileHandle.standardError.write(output)
        exit(exitCode)
    }
}
