import Foundation

enum Authorization {
    // Copy into a root-only temporary directory and verify the exact build before
    // executing. Only a base64-encoded typed request crosses the shell boundary.
    static func script(path: String, request: Request, language: Language = Language(.system)) throws -> String {
        let payload = try JSONEncoder().encode(request).base64EncodedString()
        let quoted = "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let command = """
            set -eu
            umask 077
            d=$(/usr/bin/mktemp -d /private/tmp/Arbol.XXXXXXXX)
            trap '/bin/rm -f "$d/tool"; /bin/rmdir "$d"' EXIT
            /bin/cat \(quoted) > "$d/tool"
            checksum=$(/usr/bin/openssl dgst -sha256 -r "$d/tool" | /usr/bin/cut -d ' ' -f 1)
            [ "$checksum" = "\(helperDigest)" ] || exit 31
            /bin/chmod 700 "$d/tool"
            /bin/echo '\(payload)' | /usr/bin/base64 -D | "$d/tool"
            """
        let source = command.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: "\\n")
        let prompt = language[request.action == .inspect ? "promptInspect" : "promptEnd"]
            .replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return
            "do shell script \"\(source)\" with administrator privileges with prompt \"\(prompt)\""
    }

    static func run(_ request: Request, language: Language) throws -> Reply {
        let path = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ArbolHelper").path
        let source = try script(path: path, request: request, language: language)
        let proc = Process()
        let input = Pipe()
        let output = Pipe()
        let errors = Pipe()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-"]
        proc.standardInput = input
        proc.standardOutput = output
        proc.standardError = errors
        try proc.run()
        try input.fileHandleForWriting.write(contentsOf: Data(source.utf8))
        try input.fileHandleForWriting.close()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let error = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        proc.waitUntilExit()
        if error.contains("-128") { throw Failure("cancelled") }
        guard proc.terminationStatus == 0,
            let decoded = Data(base64Encoded: data, options: .ignoreUnknownCharacters)
        else {
            throw Failure("authFailed", String(error.prefix(180)))
        }
        let reply = try JSONDecoder().decode(Reply.self, from: decoded)
        if let failure = reply.failure { throw failure }
        return reply
    }
}
