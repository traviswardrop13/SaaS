#if DEBUG && STUDIO_LIFECYCLE_FIXTURES && SONA_STUDIO_JOBS
import Foundation

@main enum StudioJobsChecks {
    enum Event {
        case queued, running, ready, interrupted, malformed, lost, wrongID, wrongOrigin, terminal
        case badUsage, wrongSource, wrongStatus, missingState, wrongContent, oversized, invalidDelay, cancel
        case server(Int)
    }
    private final class Probe {
        var ids=[String]()
        var actions=[String]()
        var requests=[URLRequest]()
        var events=[Event]()
        var change:(@MainActor () -> Void)?
        let project:StudioActivity
        init(_ project:StudioActivity) {self.project=project}
        func client(_ responses:[Event])->StudioAPI {
            events=responses
            return StudioAPI(fixture:{ [self] request in
                requests.append(request)
                guard request.url?.absoluteString=="https://app.speaksona.com/api/studio/jobs",
                      let data=request.httpBody,
                      let body=try JSONSerialization.jsonObject(with:data) as? [String:Any],
                      let action=body["action"] as? String, let jobID=body["jobId"] as? String,
                      UUID(uuidString:jobID) != nil else { throw URLError(.unsupportedURL) }
                precondition(request.httpMethod=="POST" && !request.httpShouldHandleCookies &&
                             request.cachePolicy == .reloadIgnoringLocalCacheData)
                precondition(request.value(forHTTPHeaderField:"Origin")=="https://app.speaksona.com")
                precondition(body["transaction"] as? String=="signed")
                if action=="create" {
                    precondition(Set(body.keys)==["action","jobId","transaction","original"])
                } else {
                    precondition(action=="status" && Set(body.keys)==["action","jobId","transaction"])
                }
                ids.append(jobID)
                actions.append(action)
                precondition(!events.isEmpty,"Unexpected retry")
                let event=events.removeFirst()
                var code=200
                var url=request.url!
                let item=try JSONSerialization.jsonObject(with:JSONEncoder().encode(project))
                var answer:[String:Any]=["ok":true,"state":"ready","jobId":jobID,"activity":item,"source":"ai",
                                         "usage":["inputTokens":122,"outputTokens":45,"estimatedMicros":677]]
                switch event {
                case .queued,.running:
                    code=202
                    let state:String
                    if case .queued=event {state="queued"} else {state="running"}
                    answer=["ok":true,"state":state,"jobId":jobID,"retryAfter":5]
                case .ready:
                    if let change {await change()}
                case .interrupted: throw URLError(.networkConnectionLost)
                case .malformed: answer=["ok":false,"state":"ready","jobId":jobID]
                case .lost: code=410
                case .terminal:
                    code=503
                    answer=["ok":false,"jobId":jobID,"state":"failed","error":"Unable to build."]
                case .wrongID: answer["jobId"]=UUID().uuidString
                case .wrongOrigin: url=URL(string:"https://other.test/api/studio/jobs")!
                case .badUsage: answer["usage"]=["inputTokens":122,"outputTokens":0,"estimatedMicros":677]
                case .wrongSource: answer["source"]="guided"
                case .wrongStatus: code=202
                case .missingState: answer.removeValue(forKey:"state")
                case .wrongContent:
                    var object=item as! [String:Any]
                    object["sound"]="bad"
                    answer["activity"]=object
                case .oversized: answer["extra"]=String(repeating:"a",count:42*1024)
                case .invalidDelay:
                    code=202
                    answer=["ok":true,"state":"queued","jobId":jobID,"retryAfter":-1]
                case .cancel:
                    withUnsafeCurrentTask { $0?.cancel() }
                    code=202
                    answer=["ok":true,"state":"running","jobId":jobID,"retryAfter":5]
                case .server(let status):code=status
                }
                return (try JSONSerialization.data(withJSONObject:answer),
                        HTTPURLResponse(url:url,statusCode:code,httpVersion:nil,headerFields:nil)!)
            })
        }
    }

    @MainActor static func main() async {
        let sample=StudioOriginalDocument.samples().first { $0.brief.kind=="game" }!
        let idea=sample.brief
        let project=StudioOriginal.compile(idea,sample.manuscript)!
        do {
            var used=Set<String>()
            for events:[Event] in [[.queued,.running,.ready],[.interrupted,.ready],
                                   [.queued,.interrupted,.running,.ready],[.server(502),.ready],
                                   [.server(500),.server(503),.server(504),.ready],[.ready]] {
                let probe=Probe(project)
                let built=try await probe.client(events).createOriginal(idea,transaction:"signed")
                precondition(built.activity==project && built.usage.estimatedMicros==677)
                precondition(probe.actions==["create"]+Array(repeating:"status",count:events.count-1))
                precondition(Set(probe.ids).count==1 && used.insert(probe.ids[0]).inserted)
            }
            let disallowed:[Event]=[.malformed,.lost,.wrongID,.wrongOrigin,.badUsage,.wrongSource,
                .wrongStatus,.missingState,.wrongContent,.oversized,.invalidDelay,.server(400),.server(401),
                .server(402),.server(403),.server(404),.server(409),.server(422),.server(429),.terminal]
            for event in disallowed {
                let probe=Probe(project)
                do {
                    _=try await probe.client([.queued,event]).createOriginal(idea,transaction:"signed")
                    fatalError("Invalid job accepted")
                } catch {
                    precondition(probe.actions==["create","status"])
                }
            }
            for events in [Array(repeating:Event.running,count:73),Array(repeating:Event.server(502),count:4)] {
                let probe=Probe(project)
                do {
                    _=try await probe.client(events).createOriginal(idea,transaction:"signed")
                    fatalError("Exceeded wait budget")
                } catch {
                    precondition(probe.actions==["create"]+Array(repeating:"status",count:events.count-1))
                }
            }
            for fail in [false,true] {
                let probe=Probe(project)
                var input=idea
                if fail {input.idea="My child is named Sami and my email is parent@example.test."}
                do {
                    _=try await probe.client([]).createOriginal(input,transaction:fail ? "signed":"")
                    fatalError("Sent invalid input")
                } catch {precondition(probe.requests.isEmpty)}
            }
            let cancel=Probe(project)
            let task=Task { try await cancel.client([.cancel]).createOriginal(idea,transaction:"signed") }
            do {_=try await task.value;fatalError("Cancelled request succeeded")}
            catch is CancellationError {precondition(cancel.actions==["create"])}

            let switched=Probe(project)
            let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer {try? FileManager.default.removeItem(at:directory)}
            let shelf=StudioLibrary(root:directory,api:switched.client([.queued,.ready]))
            let owner=StudioOwner(origin:"app",slot:"one",fingerprint:"owner",preview:true)
            let other=StudioOwner(origin:"app",slot:"two",fingerprint:"owner",preview:true)
            shelf.bind(StudioContext(owner:owner,connection:nil))
            switched.change={ [weak shelf] in
                shelf?.bind(StudioContext(owner:other,connection:nil))
                shelf?.bind(StudioContext(owner:owner,connection:nil))
            }
            do {
                _=try await shelf.createOriginal(idea,transaction:"signed",owner:owner)
                fatalError("Received a draft after changing sessions")
            } catch StudioFailure.changed {precondition(shelf.parent.isEmpty)}
            print("PASS one create, bounded status-only recovery, proof isolation, validation, cancellation and owner changes.")
        } catch {
            print("FAIL job request or polling contract",error)
            exit(1)
        }
    }
}
#endif
