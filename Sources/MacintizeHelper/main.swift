import CMacintizeXPC
import Foundation
import MacintizeCore

final class HelperDaemonDelegate: NSObject, NSXPCListenerDelegate, MacintizeHelperXPCProtocol {
    private var connections = Set<NSXPCConnection>()
    private let lock = NSLock()

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        // Strict kernel audit_token_t + designated requirement check.
        // Fails closed on unsigned/ad-hoc builds.
        guard CodeSignatureVerifier.isAuthorizedXPCClient(connection: newConnection) else {
            return false
        }

        newConnection.exportedInterface = NSXPCInterface(with: MacintizeHelperXPCProtocol.self)
        newConnection.exportedObject = self
        newConnection.invalidationHandler = { [weak self, weak newConnection] in
            guard let self, let newConnection else { return }
            self.lock.lock()
            self.connections.remove(newConnection)
            let isEmpty = self.connections.isEmpty
            self.lock.unlock()
            if isEmpty {
                exit(0)
            }
        }

        lock.lock()
        connections.insert(newConnection)
        lock.unlock()
        newConnection.resume()
        return true
    }

    func ping(withReply reply: @escaping (Bool, String) -> Void) {
        reply(true, "macintize helper ready (\(MacintizeConstants.version))")
    }

    func perform(requestData: Data, withReply reply: @escaping (Data) -> Void) {
        let response: PrivilegedOperationResponse
        guard let connection = NSXPCConnection.current() else {
            let err = PrivilegedOperationResponse(succeeded: false, message: "Missing XPC caller context.")
            reply((try? JSONEncoder().encode(err)) ?? Data())
            return
        }

        var token = audit_token_t()
        guard MacintizeGetXPCAuditToken(connection, &token) else {
            let err = PrivilegedOperationResponse(succeeded: false, message: "Could not verify caller audit token.")
            reply((try? JSONEncoder().encode(err)) ?? Data())
            return
        }

        let callerUID = audit_token_to_euid(token)
        let callerGID = audit_token_to_egid(token)

        do {
            let request = try JSONDecoder().decode(PrivilegedOperationRequest.self, from: requestData)
            response = PrivilegedActionExecutor.execute(request, callerUID: callerUID, callerGID: callerGID)
        } catch {
            response = PrivilegedOperationResponse(succeeded: false, message: "Invalid request payload: \(error.localizedDescription)")
        }

        reply((try? JSONEncoder().encode(response)) ?? Data())
    }
}

let delegate = HelperDaemonDelegate()
let listener = NSXPCListener(machServiceName: MacintizeConstants.helperBundleID)
listener.delegate = delegate
listener.resume()
RunLoop.main.run()
