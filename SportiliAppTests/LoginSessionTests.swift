import XCTest
@testable import SportiliApp

/// LoginSession with in-memory reads: no Firebase is touched.
final class LoginSessionTests: XCTestCase {
    private var pending: [String: (Result<Any?, Error>) -> Void] = [:]
    private var saved: (String, Bool)?
    private var signInError: Error?

    private func makeSession() -> LoginSession {
        LoginSession(
            read: { [unowned self] path, completion in
                pending[path] = completion
                return { [unowned self] in pending[path] = nil }
            },
            signIn: { [unowned self] _, completion in completion(signInError) },
            save: { [unowned self] code, admin in saved = (code, admin) }
        )
    }

    private func emit(_ path: String, _ value: Any?) { pending.removeValue(forKey: path)?(.success(value)) }

    func testValidUserLogsIn() {
        let login = makeSession()
        login.start(code: "valid")
        emit("fausto", "admin-code")
        emit("users/valid", ["nome": "Test"])
        XCTAssertTrue(login.isLoggedIn)
        XCTAssertEqual(saved?.0, "valid")
        XCTAssertEqual(saved?.1, false)
    }

    func testUnknownCodeFails() {
        let login = makeSession()
        login.start(code: "unknown")
        emit("fausto", "admin-code")
        emit("users/unknown", nil)
        XCTAssertFalse(login.isLoggedIn)
        XCTAssertNotNil(login.errorMessage)
    }

    func testAdminCodeExplainsAndroidPanel() {
        let login = makeSession()
        login.start(code: "admin-code")
        emit("fausto", "admin-code")
        XCTAssertFalse(login.isLoggedIn)
        XCTAssertFalse(login.isLoading)
        XCTAssertEqual(login.errorMessage, LoginSession.adminOnAndroidMessage)
        XCTAssertNil(saved)
    }

    func testInvalidPathCharactersAreRejected() {
        for code in ["a/b", "a.b", "a#b", "a$b", "a[b", "a]b"] {
            let login = makeSession()
            login.start(code: code)
            emit("fausto", "admin-code")
            XCTAssertFalse(login.isLoggedIn, code)
            XCTAssertNil(pending["users/" + code], code)
        }
    }

    func testAuthErrorThenRetry() {
        let login = makeSession()
        signInError = NSError(domain: "auth", code: 1)
        login.start(code: "valid")
        emit("fausto", "admin-code")
        emit("users/valid", ["nome": "Test"])
        XCTAssertFalse(login.isLoggedIn)
        signInError = nil
        login.start(code: "valid")
        emit("fausto", "admin-code")
        emit("users/valid", ["nome": "Test"])
        XCTAssertTrue(login.isLoggedIn)
    }
}
