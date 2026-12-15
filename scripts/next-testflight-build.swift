import CryptoKit
import Foundation

struct AppStoreConnect {
    private struct Response<Item: Decodable>: Decodable {
        struct Links: Decodable {
            let next: URL?
        }
        let data: [Item]
        let links: Links?
        let included: [Build]?
    }

    private struct App: Decodable {
        let id: String
    }

    private struct Upload: Decodable {
        struct Attributes: Decodable {
            let cfBundleVersion: String
        }
        let attributes: Attributes
    }

    private struct Build: Decodable {
        struct Attributes: Decodable {
            let processingState: String
            let expired: Bool?
            let buildAudienceType: String?
        }
        let id: String
        let attributes: Attributes
    }

    private struct BetaGroup: Decodable {
        struct Attributes: Decodable {
            let name: String
            let isInternalGroup: Bool
        }
        let id: String
        let attributes: Attributes
    }

    private struct BetaDetail: Decodable {
        struct Attributes: Decodable {
            let externalBuildState: String
            let autoNotifyEnabled: Bool
        }
        let id: String
        let attributes: Attributes
    }

    private struct Localization: Decodable {
        struct Attributes: Decodable {
            let locale: String
        }
        let id: String
        let attributes: Attributes
    }

    private let host = "api.appstoreconnect.apple.com"
    private let token: String
    private let session: URLSession

    init(token: String, session: URLSession = .shared) {
        self.token = token
        self.session = session
    }

    init(keyID: String, issuerID: String, key: P256.Signing.PrivateKey, session: URLSession = .shared) throws {
        self.session = session
        let now = Int(Date().timeIntervalSince1970)
        let header = try JSONEncoder().encode(["alg": "ES256", "kid": keyID, "typ": "JWT"])
        let claims = try JSONSerialization.data(withJSONObject: [
            "iss": issuerID, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"
        ])
        let unsigned = "\(Self.base64URL(header)).\(Self.base64URL(claims))"
        let signature = try key.signature(for: Data(unsigned.utf8)).rawRepresentation
        token = "\(unsigned).\(Self.base64URL(signature))"
    }

    func nextBuild(bundleID: String, version: String, floor: Int) async throws -> Int {
        let app = try await app(bundleID: bundleID)

        var highest = floor
        var page: URL? = url("/v1/apps/\(app.id)/buildUploads", [
            "filter[platform]": "IOS",
            "filter[cfBundleShortVersionString]": version,
            "fields[buildUploads]": "cfBundleVersion",
            "limit": "200"
        ])
        while let next = page {
            let uploads: Response<Upload> = try await get(next)
            for upload in uploads.data {
                // A larger first component also exceeds any dotted build number.
                if let major = Int(upload.attributes.cfBundleVersion.prefix(while: { $0.isASCII && $0.isNumber })) {
                    highest = max(highest, major)
                }
            }
            page = uploads.links?.next
        }
        guard highest < 9999 else {
            throw Failure("The build number has reached 9999. Advance the marketing version and reset its build number.")
        }
        return highest + 1
    }

    func publishNotes(bundleID: String, version: String, buildNumber: Int, notes: String) async throws {
        let app = try await app(bundleID: bundleID)
        let uploadsURL = url("/v1/apps/\(app.id)/buildUploads", [
            "filter[platform]": "IOS",
            "filter[cfBundleShortVersionString]": version,
            "filter[cfBundleVersion]": String(buildNumber),
            "fields[buildUploads]": "build",
            "fields[builds]": "processingState",
            "include": "build"
        ])
        for attempt in 1...30 {
            let uploads: Response<App> = try await get(uploadsURL)
            if let build = uploads.included?.first {
                switch build.attributes.processingState {
                case "VALID":
                    try await saveNotes(notes, buildID: build.id)
                    return
                case "FAILED", "INVALID":
                    throw Failure("App Store Connect could not process TestFlight build \(version) (\(buildNumber)).")
                default:
                    break
                }
            }
            if attempt < 30 {
                try await Task.sleep(for: .seconds(15))
            }
        }
        throw Failure("TestFlight build \(version) (\(buildNumber)) did not finish processing in time to publish notes.")
    }

    func promoteExternal(bundleID: String, version: String, buildNumber: Int, dryRun: Bool) async throws -> String {
        let app = try await app(bundleID: bundleID)
        let label = "\(version) (\(buildNumber))"
        let builds: Response<Build> = try await get(url("/v1/builds", [
            "filter[app]": app.id,
            "filter[preReleaseVersion.platform]": "IOS",
            "filter[preReleaseVersion.version]": version,
            "filter[version]": String(buildNumber),
            "fields[builds]": "processingState,expired,buildAudienceType"
        ]))
        guard builds.data.count == 1, let build = builds.data.first else {
            throw Failure("Expected one uploaded iOS build for \(label). Check App Store Connect for the exact version and build number.")
        }
        guard build.attributes.processingState == "VALID", build.attributes.expired == false else {
            throw Failure("Build \(label) must finish processing successfully and still be active.")
        }
        guard build.attributes.buildAudienceType == "APP_STORE_ELIGIBLE" else {
            throw Failure("Build \(label) is Internal Only or lacks external eligibility. Choose an external-eligible upload.")
        }

        var matchingGroups: [BetaGroup] = []
        var groupPage: URL? = url("/v1/apps/\(app.id)/betaGroups", [
            "fields[betaGroups]": "name,isInternalGroup", "limit": "200"
        ])
        while let next = groupPage {
            let groups: Response<BetaGroup> = try await get(next)
            matchingGroups += groups.data.filter { $0.attributes.name == "external" && !$0.attributes.isInternalGroup }
            groupPage = groups.links?.next
        }
        guard matchingGroups.count == 1, let group = matchingGroups.first else {
            throw Failure("Expected one external TestFlight group named “external”.")
        }

        let membershipPath = "/v1/betaGroups/\(group.id)/relationships/builds"
        var membershipPage: URL? = url(membershipPath, ["limit": "200"])
        var linked = false
        while let next = membershipPage {
            let members: Response<App> = try await get(next)
            if members.data.contains(where: { $0.id == build.id }) {
                linked = true
                break
            }
            membershipPage = members.links?.next
        }

        let detailURL = url("/v1/builds/\(build.id)/buildBetaDetail")
        var detail = try await getBetaDetail(detailURL)
        let state = detail.attributes.externalBuildState
        let reviewStates = ["READY_FOR_BETA_SUBMISSION", "WAITING_FOR_BETA_REVIEW", "IN_BETA_REVIEW"]
        let launchStates = ["BETA_APPROVED", "READY_FOR_BETA_TESTING"]
        if dryRun {
            let membership = linked ? "already in" : "not in"
            return "Build \(label) is \(membership) the external group. Apple status: \(state)."
        }
        guard reviewStates.contains(state) || launchStates.contains(state) || state == "IN_BETA_TESTING" else {
            throw Failure("Build \(label) can’t start external testing (\(state)). Check its TestFlight status in App Store Connect.")
        }

        if reviewStates.contains(state), !detail.attributes.autoNotifyEnabled {
            _ = try await send(url("/v1/buildBetaDetails/\(detail.id)"), method: "PATCH", payload: [
                "type": "buildBetaDetails", "id": detail.id, "attributes": ["autoNotifyEnabled": true]
            ])
        }

        let buildLink = ["type": "builds", "id": build.id]
        if !linked {
            _ = try await send(url(membershipPath), method: "POST", payload: [buildLink])
            // Attaching a group can start testing or change the build's review state.
            detail = try await getBetaDetail(detailURL)
        }

        let resource: String
        let outcome: String
        switch detail.attributes.externalBuildState {
        case "READY_FOR_BETA_SUBMISSION":
            resource = "betaAppReviewSubmissions"
            outcome = "attached to the external group and submitted for beta review. TestFlight will notify testers after approval"
        case "WAITING_FOR_BETA_REVIEW", "IN_BETA_REVIEW":
            return "Build \(label) is attached to the external group and pending beta review. TestFlight will notify testers after approval."
        case "BETA_APPROVED", "READY_FOR_BETA_TESTING":
            resource = "buildBetaNotifications"
            outcome = "attached to the external group and testers were notified"
        case "IN_BETA_TESTING":
            return "Build \(label) is \(linked ? "already " : "")available to the external group."
        default:
            throw Failure("Build \(label) is attached to the external group, but Apple reports \(detail.attributes.externalBuildState). Check its status in App Store Connect.")
        }
        _ = try await send(url("/v1/\(resource)"), method: "POST", payload: [
            "type": resource, "relationships": ["build": ["data": buildLink]]
        ])
        return "Build \(label) was \(outcome)."
    }

    private func getBetaDetail(_ url: URL) async throws -> BetaDetail {
        struct DetailResponse: Decodable { let data: BetaDetail }
        return try JSONDecoder().decode(DetailResponse.self, from: await send(url)).data
    }

    private func app(bundleID: String) async throws -> App {
        let apps: Response<App> = try await get(url("/v1/apps", ["filter[bundleId]": bundleID]))
        guard let app = apps.data.first else {
            throw Failure("App Store Connect has no accessible app for \(bundleID).")
        }
        return app
    }

    private func saveNotes(_ notes: String, buildID: String) async throws {
        let type = "betaBuildLocalizations"
        let locale = "en-US"
        let localizations: Response<Localization> = try await get(url("/v1/builds/\(buildID)/\(type)", [
            "fields[betaBuildLocalizations]": "locale",
            "limit": "200"
        ]))
        if let localization = localizations.data.first(where: { $0.attributes.locale == locale }) {
            let payload: [String: Any] = ["type": type, "id": localization.id, "attributes": ["whatsNew": notes]]
            _ = try await send(url("/v1/\(type)/\(localization.id)"), method: "PATCH", payload: payload)
        } else {
            let payload: [String: Any] = [
                "type": type,
                "attributes": ["locale": locale, "whatsNew": notes],
                "relationships": ["build": ["data": ["type": "builds", "id": buildID]]]
            ]
            _ = try await send(url("/v1/\(type)"), method: "POST", payload: payload)
        }
    }

    private func url(_ path: String, _ query: [String: String] = [:]) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        if !query.isEmpty {
            components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        return components.url!
    }

    private func get<Item: Decodable>(_ url: URL) async throws -> Response<Item> {
        try JSONDecoder().decode(Response<Item>.self, from: await send(url))
    }

    private func send(_ url: URL, method: String = "GET", payload: Any? = nil) async throws -> Data {
        guard url.scheme == "https", url.host == host else {
            throw Failure("App Store Connect returned an unexpected pagination URL.")
        }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpMethod = method
        if let payload {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: ["data": payload])
        }
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw Failure("App Store Connect returned HTTP \(code) for \(method) \(url.path).")
        }
        return data
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

do {
    let args = CommandLine.arguments
    let env = ProcessInfo.processInfo.environment
    let option = args.count > 5 ? args[5] : nil
    guard args.count == 5 || (args.count == 7 && option == "--notes-file") ||
            (args.count == 6 && (option == "--promote-external" || option == "--check-external")),
          let buildNumber = Int(args[4]), buildNumber > 0 else {
        throw Failure("Provide the key path or --token-stdin, bundle ID, marketing version, and build number. Optional operation: --notes-file PATH, --check-external, or --promote-external.")
    }
    let api: AppStoreConnect
    if args[1] == "--token-stdin" {
        guard let token = readLine(), token.range(of: #"^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$"#, options: .regularExpression) != nil else {
            throw Failure("App Store Connect authentication did not return a valid token.")
        }
        api = AppStoreConnect(token: token)
    } else {
        guard let keyID = env["APP_STORE_CONNECT_API_KEY"], !keyID.isEmpty,
              let issuerID = env["ISSUER_ID"], !issuerID.isEmpty else {
            throw Failure("Set the App Store Connect API key ID and issuer ID.")
        }
        let pem = try String(contentsOfFile: args[1], encoding: .utf8)
        let key = try P256.Signing.PrivateKey(pemRepresentation: pem)
        api = try AppStoreConnect(keyID: keyID, issuerID: issuerID, key: key)
    }
    if option == "--promote-external" || option == "--check-external" {
        print(try await api.promoteExternal(bundleID: args[2], version: args[3], buildNumber: buildNumber,
                                            dryRun: option == "--check-external"))
    } else if option == "--notes-file" {
        let contents = try String(contentsOfFile: args[6], encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !contents.isEmpty else { throw Failure("TestFlight notes are empty.") }
        let notes = contents.utf8.count <= 3800 ? contents : String(decoding: contents.utf8.prefix(3790), as: UTF8.self) + "…"
        try await api.publishNotes(bundleID: args[2], version: args[3], buildNumber: buildNumber, notes: notes)
    } else {
        print(try await api.nextBuild(bundleID: args[2], version: args[3], floor: buildNumber))
    }
} catch {
    FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
    exit(EXIT_FAILURE)
}
