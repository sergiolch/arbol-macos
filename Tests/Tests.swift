import Foundation

func check(_ condition: Bool, _ title: String) throws {
    guard condition else { throw Failure("FALLÓ · \(title)") }
    print("✓ \(title)")
}

func fixture(_ ignore: Bool, _ body: ([Entry]) throws -> Void) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath + "/.build/ArbolFixture")
    process.arguments = ignore ? ["ignore"] : []
    try process.run()
    let pid = process.processIdentifier
    var branch: [Entry] = []
    defer {
        for e in branch.reversed() where e.id.current { kill(e.pid, SIGKILL) }
        if process.isRunning { process.terminate() }
        process.waitUntilExit()
    }
    for _ in 0..<50 {
        usleep(20000)
        branch = try Tree.read(metrics: true).branch(pid)
        if branch.count == 3 { break }
    }
    try check(
        branch.count == 3 && branch.allSatisfy { $0.name == "ArbolFixture" } && branch[1].parent == pid
            && branch[2].parent == branch[1].pid, "Árbol real de tres niveles")
    try body(branch)
}

func fake(_ pid: PID, _ parent: PID, _ name: String, _ start: UInt64 = 1) -> Entry {
    Entry(id: Identity(pid: pid, start: start), parent: parent, uid: 502, name: name, ticks: 0, bytes: 1)
}

func simulate() throws {
    let all = [
        fake(1, 0, "launchd"), fake(201001, 1, "PhpStorm"), fake(201002, 201001, "node"),
        fake(201003, 201002, "vite"), fake(201004, 201002, "npm"), fake(201005, 201001, "git"),
        fake(201006, 201001, "java"),
    ]
    let tree = Tree(Dictionary(uniqueKeysWithValues: all.map { ($0.pid, $0) }))
    let display = tree.context(tree.matches("NODE"))
    try check(
        display == [1, 201001, 201002, 201003, 201004], "Filtrar conserva padres e hijos, sin incluir hermanos")
    let branch = tree.branch(201001)
    try check(
        branch.count == 6 && Set(branch.map(\.pid)).subtracting(display) == [201005, 201006],
        "La revisión incluye dos procesos ocultos")
    let request = Request(.terminate, true, branch)
    var sent: [PID] = []
    var prompted = false
    let result = try Operations.execute(
        request, read: { tree }, exists: { _ in true },
        signal: { pid, sig in
            if sig != 0 { sent.append(pid) }
            return pid == 201006 ? EPERM : 0
        },
        authorize: { _ in
            prompted = true
            return Reply(failure: Failure("cancelled"))
        })
    try check(
        result.failure?.message.key == "cancelled" && prompted && sent.isEmpty,
        "Cancelar la autorización de una rama mixta deja cero señales de cierre")
    var extra = tree.byPID
    extra[201008] = fake(201008, 201002, "nuevo")
    var calls = 0
    let changed = try Operations.execute(
        request,
        read: {
            calls += 1
            return calls == 1 ? tree : Tree(extra)
        }, exists: { _ in true },
        signal: { pid, sig in
            if sig != 0 { sent.append(pid) }
            return 0
        })
    try check(changed.changed && sent.isEmpty, "Un hijo nuevo obliga a confirmar de nuevo")
    var replacement = tree.byPID
    replacement[201003] = fake(201003, 201002, "otro", 2)
    let reused = try Operations.validate(request, in: Tree(replacement))
    try check(!reused, "Se detecta la reutilización del PID de un hijo")
    let blocked = (try? Operations.validate(Request(.force, false, [all[0]]), in: tree)) == nil
    try check(blocked, "Protección de launchd")
    let actual = try Operations.execute(
        request, read: { tree }, exists: { _ in true },
        signal: { pid, sig in
            if sig != 0 { sent.append(pid) }
            return 0
        })
    try check(
        actual.failures.isEmpty && sent == branch.reversed().map(\.pid),
        "Los descendientes reciben la señal antes que el padre")
}

func helperTest(_ item: Entry) throws {
    let path = FileManager.default.currentDirectoryPath + "/Arbol.app/Contents/Helpers/ArbolHelper"
    let script = try Authorization.script(path: path, request: Request(.inspect, false, [item]))
    guard let range = script.range(of: " with administrator privileges") else {
        throw Failure("Falta el marcador de autorización")
    }
    // Exercise quoting, digest, transport and response as the current user.
    let unprivileged = String(script[..<range.lowerBound])
    let sub = Process()
    let output = Pipe()
    sub.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    sub.arguments = ["-e", unprivileged]
    sub.standardOutput = output
    try sub.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    sub.waitUntilExit()
    guard sub.terminationStatus == 0, let json = Data(base64Encoded: data, options: .ignoreUnknownCharacters)
    else {
        throw Failure("Error al ejecutar el auxiliar sin elevar privilegios")
    }
    let reply = try JSONDecoder().decode(Reply.self, from: json)
    try check(reply.details?.path.contains("ArbolFixture") == true, "Auxiliar verificado sin elevar privilegios")
}

func localizationTests() throws {
    let name = "local.sergio.arbol.tests." + UUID().uuidString
    let settings = UserDefaults(suiteName: name)!
    defer { settings.removePersistentDomain(forName: name) }
    try check(LanguageChoice.saved(in: settings) == .system, "La primera ejecución usa el idioma del sistema")
    try check(
        LanguageChoice.system.resolve(["es-AR", "en-US"]) == "es"
            && LanguageChoice.system.resolve(["fr-FR", "en-GB", "es"]) == "en"
            && LanguageChoice.system.resolve(["pt-BR", "es_419"]) == "es"
            && LanguageChoice.system.resolve(["de-DE"]) == "en",
        "Preferencias regionales, orden y alternativa en inglés")
    LanguageChoice.es.save(in: settings)
    try check(LanguageChoice.saved(in: settings).resolve(["en-US"]) == "es", "La elección manual persiste")
    LanguageChoice.system.save(in: settings)
    try check(
        settings.object(forKey: LanguageChoice.key) == nil
            && LanguageChoice.saved(in: settings).resolve(["en-US"]) == "en",
        "Sistema elimina la preferencia explícita")

    let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Arbol.app")
    guard let app = Bundle(url: url) else { throw Failure("No se encontró Arbol.app") }
    let es = Language(.es, resources: app)
    let en = Language(.en, resources: app)
    func catalog(_ code: String) throws -> [String: String] {
        let data = try Data(
            contentsOf: url.appendingPathComponent("Contents/Resources/\(code).lproj/Localizable.strings"))
        return try PropertyListDecoder().decode([String: String].self, from: data)
    }
    let spanish = try catalog("es")
    let english = try catalog("en")
    try check(
        spanish.keys == english.keys
            && spanish.keys.allSatisfy { key in
                let a = es[key]
                let b = en[key]
                return a == spanish[key] && b == english[key] && !a.isEmpty && !b.isEmpty
                    && a.components(separatedBy: "%@").count == b.components(separatedBy: "%@").count
            }, "Los dos catálogos de la app tienen las mismas claves y parámetros")
    try check(
        es["column.memory"] == "Memoria" && en["column.memory"] == "Memory"
            && es.count(1, "row", "rows") == "1 fila visible" && en.count(2, "row", "rows") == "2 visible rows",
        "Encabezados y plurales en ambos idiomas")
    let reply = Reply(failure: Failure("protected", "Ejemplo", "45"))
    let restored = try JSONDecoder().decode(Reply.self, from: JSONEncoder().encode(reply))
    try check(
        restored.failure?.message.localized(en).contains("protected process (Ejemplo, PID 45)") == true
            && restored.failure?.message.localized(es).contains("proceso protegido (Ejemplo, PID 45)") == true,
        "Los mensajes del auxiliar se traducen sin cambiar los datos del proceso")
    let request = Request(.inspect, false, [])
    let script = try Authorization.script(path: "/test", request: request, language: en)
    try check(script.contains(en["promptInspect"]), "El permiso de consulta usa el idioma elegido")
}

func responsivenessTests() throws {
    let model = Model()
    var entries = [
        fake(1, 0, "launchd"), fake(202001, 1, "Dropbox"), fake(202002, 202001, "Dropbox"),
        fake(202003, 202002, "Dropbox Helper"), fake(202004, 1, "Editor"),
    ]
    entries[2].cpu = 0
    entries[1].cpu = 100
    var tree = Tree(Dictionary(uniqueKeysWithValues: entries.map { ($0.pid, $0) }))
    tree.unresponsive = [202002, 202004]
    model.tree = tree
    model.expand(false)
    model.unresponsiveOnly = true
    try check(
        Set(model.lines.map(\.item.pid)) == [202002, 202004]
            && model.lines.allSatisfy { $0.level == 0 && $0.count == 0 },
        "El filtro muestra las apps marcadas incluso en ramas contraídas, independientemente de la CPU")
    try check(
        model.tree.branch(202002).map(\.pid) == [202002, 202003],
        "El filtro conserva los hijos para la revisión del cierre")
    model.query = "Dropbox"
    try check(model.lines.map(\.item.pid) == [202002], "La búsqueda no marca otros procesos con el mismo nombre")
    model.query = ""
    model.tree.unresponsive = []
    model.rebuild()
    try check(model.lines.isEmpty, "Una app recuperada sale del filtro")
    model.tree.unresponsive = nil
    model.rebuild()
    try check(
        model.lines.isEmpty && model.tree.unresponsive == nil,
        "La falta de datos se distingue de cero apps bloqueadas")
    model.unresponsiveOnly = false
    try check(
        model.lines.map(\.item.pid).contains(202001) && !model.lines.map(\.item.pid).contains(202002),
        "Al salir del filtro se recupera la jerarquía anterior")
}

@main enum Suite {
    static func main() {
        do {
            try localizationTests()
            try simulate()
            try responsivenessTests()
            try fixture(false) { items in
                let details = Details.read(items[0].id)
                try check(
                    details.rows.contains { $0.kind == 2 && $0.a == "/dev/null" }, "Archivo de prueba abierto")
                try check(
                    details.rows.contains {
                        $0.kind == 3 && $0.a.contains("LISTEN") && $0.b.contains("127.0.0.1")
                    }, "Puerto TCP local en escucha")
                try check(details.rows.contains { $0.kind == 4 }, "Inspección de hilos")
                try helperTest(items[0])
                let request = Request(.terminate, false, [items[0]])
                _ = try Operations.execute(request)
                usleep(250000)
                try check(
                    !items[0].id.current && items[1].id.current && items[2].id.current,
                    "Cierre individual conserva hijos de prueba")
            }
            try fixture(true) { items in
                _ = try Operations.execute(Request(.terminate, true, items))
                usleep(250000)
                try check(
                    !items[0].id.current && !items[1].id.current && items[2].id.current,
                    "El cierre normal respeta al hijo que ignora SIGTERM")
                let current = try Tree.read()
                guard let remaining = current.byPID[items[2].pid], remaining.id == items[2].id else {
                    throw Failure("Falta el hijo de prueba")
                }
                _ = try Operations.execute(Request(.force, false, [remaining]))
                usleep(250000)
                try check(!remaining.id.current, "Cierre forzado explícito")
            }
            try fixture(false) { items in
                _ = try Operations.execute(Request(.force, true, items))
                usleep(250000)
                try check(items.allSatisfy { !$0.id.current }, "Cierre forzado de la rama completa")
            }
            print("Pruebas completadas.")
        } catch {
            fputs(error.localizedDescription + "\n", stderr)
            exit(1)
        }
    }
}
