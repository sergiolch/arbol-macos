import Foundation

// One authorized operation per invocation. No resident service or privileged files.
@main
enum Helper {
    static func main() {
        do {
            let data = FileHandle.standardInput.readDataToEndOfFile()
            let request = try JSONDecoder().decode(Request.self, from: data)
            output(try Operations.execute(request))
        } catch {
            output(Reply(failure: Failure(error)))
        }
    }

    static func output(_ reply: Reply) {
        if let data = try? JSONEncoder().encode(reply) { print(data.base64EncodedString()) }
    }
}
