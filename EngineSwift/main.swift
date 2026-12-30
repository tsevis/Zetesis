import Foundation

// zetesis-engine <job>, with what the job is about as JSON on standard input: a renamed topic can move more books
// than a command line holds. Where the library is comes from the environment (EngineHome).

let jobs = ["set-topic": SetTopic.run, "noted": Noted.run]

func complain(_ text: String) { FileHandle.standardError.write(Data("zetesis-engine: \(text)\n".utf8)) }

guard CommandLine.arguments.count == 2, let job = jobs[CommandLine.arguments[1]] else {
    complain("one job is needed, of: \(jobs.keys.sorted().joined(separator: ", "))")
    exit(EX_USAGE)
}
do {
    let home = try EngineHome(environment: ProcessInfo.processInfo.environment)
    try job(FileHandle.standardInput.readToEnd() ?? Data(), home)
} catch {
    complain(error.localizedDescription)
    exit(EXIT_FAILURE)
}
