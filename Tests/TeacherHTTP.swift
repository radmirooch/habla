import Foundation

// Uses only the temporary loopback mock server created by Tools/teacher-test.py.
@main struct TeacherHTTP {
    static func main() async throws {
        guard let value = CommandLine.arguments.last,let port = UInt16(value) else { fatalError("Port required") }
        func endpoint(_ path:String) throws -> TeacherAPI {
            try TeacherAPI(address:"http://127.0.0.1:\(port)/"+path,model:"test-only",token:"synthetic-token")
        }
        let teacher = try endpoint("chat")
        let text = try await teacher.ask("Hola")
        precondition(text == "¿Querés tomar un café?")
        let history = [TeacherAPI.Message(role:"user",content:"unrelated synthetic text")]
        let raw = try await teacher.ask("Yo no sabe.",history:history,grammar:true)
        let lesson = try TeacherAPI.lesson(raw,source:"Yo no sabe.")
        precondition(lesson?.correction == "Yo no sé.")
        for status in [307,401,429,503] {
            do {
                _ = try await endpoint(String(status)).ask("Hola")
                preconditionFailure("Accepted HTTP error")
            } catch TeacherAPI.Failure.server(let code) { precondition(code == status) }
        }
        do {
            _ = try await endpoint("bad").ask("Hola")
            preconditionFailure("Accepted incomplete payload")
        } catch TeacherAPI.Failure.malformed {}
        print("PASS · loopback chat, grammar, no redirects, invalid credentials, busy server and malformed reply")
    }
}
