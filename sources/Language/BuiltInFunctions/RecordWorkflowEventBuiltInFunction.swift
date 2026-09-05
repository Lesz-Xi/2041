//
//  RecordWorkflowEventBuiltInFunction.swift
//  iTerm2SharedARC
//
//  iterm2.record_workflow_event — live Context work ingest.
//  Same unix-domain API as set_status. Does not set tab status.
//

import Foundation

@objc(iTermRecordWorkflowEventBuiltInFunction)
class RecordWorkflowEventBuiltInFunction: NSObject {
}

extension RecordWorkflowEventBuiltInFunction: iTermBuiltInFunctionProtocol {
    private static let eventArg = "event"

    private static func error(message: String) -> NSError {
        NSError(domain: "com.iterm2.record-workflow-event",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: message])
    }

    static func register() {
        let builtInFunction = iTermBuiltInFunction(
            name: "record_workflow_event",
            arguments: [eventArg: NSString.self],
            optionalArguments: [],
            defaultValues: ["session_id": iTermVariableKeySessionID],
            context: .session,
            sideEffectsPlaceholder: "[record_workflow_event]") { parameters, completion in
                DLog("record_workflow_event")
                guard iTermUserDefaults.contextWorkRecordsEnabled else {
                    completion(nil, error(message: "Context work records are disabled"))
                    return
                }
                guard let sessionID = parameters["session_id"] as? String, !sessionID.isEmpty else {
                    completion(nil, error(message: "Missing session_id"))
                    return
                }
                guard let session = iTermController.sharedInstance().anySession(withGUID: sessionID) else {
                    completion(nil, error(message: "No such session"))
                    return
                }
                guard let json = parameters[eventArg] as? String, !json.isEmpty,
                      let data = json.data(using: .utf8) else {
                    completion(nil, error(message: "event JSON is required"))
                    return
                }
                let host = ContextWorkHostBinding(
                    sessionID: session.guid,
                    directory: session.currentLocalWorkingDirectory ?? "")
                do {
                    let event = try ContextWorkLiveIngest.ingest(jsonData: data, host: host)
                    let appended = try ContextWorkLiveHub.shared.record(event)
                    completion([
                        "work_id": event.workID.rawValue,
                        "event_id": event.eventID.rawValue,
                        "appended": appended
                    ], nil)
                } catch let ingest as ContextIngestError {
                    completion(nil, ingest as NSError)
                } catch {
                    completion(nil, error as NSError)
                }
            }
        iTermBuiltInFunctions.sharedInstance().register(builtInFunction, namespace: "iterm2")
    }
}
