import Foundation

final class MockHTTP: URLProtocol {
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() {
    let url = request.url!
    let host = url.host!
    let path = url.path
    let bearer = request.value(forHTTPHeaderField: "Authorization")
    var body = "{}"
    var code = 200
    switch host {
    case "openrouter.ai", "api.openai.com", "demo.invalid":
      precondition(bearer == "Bearer fake")
      if path.contains("audio/speech") {
        precondition(host == "openrouter.ai" && request.httpMethod == "POST")
        body = "bytes"
      } else if path.contains("transcriptions") {
        body = #"{"text":"hello","words":[{"word":"hello","start":0.0,"end":0.6}]}"#
      } else {
        body = #"{"choices":[{"message":{"content":"test"}}]}"#
      }
    case "api.anthropic.com":
      precondition(request.value(forHTTPHeaderField: "x-api-key") == "fake")
      body = #"{"content":[{"type":"text","text":"test"}]}"#
    case "generativelanguage.googleapis.com":
      precondition(request.value(forHTTPHeaderField: "x-goog-api-key") == "fake")
      body = #"{"candidates":[{"content":{"parts":[{"text":"test"}]}}]}"#
    case "api.elevenlabs.io":
      precondition(request.value(forHTTPHeaderField: "xi-api-key") == "fake")
      body = "bytes"
    case "api.fish.audio":
      precondition(bearer == "Bearer fake")
      body = "bytes"
    case "queue.fal.run":
      precondition(bearer == "Key fake")
      if path.hasSuffix("/check") {
        body = #"{"status":"COMPLETED"}"#
      } else if path.hasSuffix("/result") {
        body =
          #"{"images":[{"url":"https://fixture.fal.media/i.jpg"}],"video":{"url":"https://fixture.fal.media/v.mp4"}}"#
      } else {
        body =
          #"{"request_id":"job","status_url":"https://queue.fal.run/check","response_url":"https://queue.fal.run/result"}"#
      }
    case "api.dev.runwayml.com":
      precondition(bearer == "Bearer fake")
      body =
        path.contains("tasks")
        ? #"{"status":"SUCCEEDED","output":["https://fixture.runwayml.com/v.mp4"]}"#
        : #"{"id":"task"}"#
    case "fixture.fal.media", "fixture.runwayml.com":
      precondition(bearer == nil)
      body = "bytes"
    default:
      code = 401
      body = "fake"
    }
    client?.urlProtocol(
      self,
      didReceive: HTTPURLResponse(url: url, statusCode: code, httpVersion: nil, headerFields: nil)!,
      cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Data(body.utf8))
    client?.urlProtocolDidFinishLoading(self)
  }
  override func stopLoading() {}
}
@main struct Checks {
  static func main() async throws {
    let models = Client.parseModels([
      "data": [
        [
          "id": "test/model", "pricing": ["prompt": "0.000001", "completion": "0.000003"],
          "context_length": 2048,
        ]
      ]
    ])
    precondition(models.count == 1 && models[0].estimate("Test", completion: 500)! > 0.001)
    let conf = URLSessionConfiguration.ephemeral
    conf.protocolClasses = [MockHTTP.self]
    let mock = URLSession(configuration: conf)
    for a in Provider.allCases where a != .codexCLI {
      var options = Config(a)
      options.endpoint = "https://demo.invalid/v1/chat/completions"
      let c = Client(provider: a, config: options, key: "fake", session: mock, pollSeconds: 0.001)
      for t in a.tasks where t != "Transcribe" && t != "Word captions" {
        let answer = try await c.create(
          "test", task: t, portrait: true, image: t == "Image to video" ? Data([1, 2, 3]) : nil,
          record: { _ in })
        switch answer {
        case .text(let str): precondition(str == "test")
        case .file(let data, _): precondition(String(decoding: data, as: UTF8.self) == "bytes")
        }
      }
      if a.tasks.contains("Write") {
        let image = Data([255, 216, 255, 7, 255, 217])
        let payload = try c.chatBody("Test", pictures: [image, image])
        let data = try JSONSerialization.data(
          withJSONObject: payload, options: .withoutEscapingSlashes)
        let json = String(decoding: data, as: UTF8.self)
        let element = a == .google ? "inlineData" : a == .claude ? "media_type" : "image_url"
        precondition(
          json.contains(element)
            && json.components(separatedBy: image.base64EncodedString()).count == 3)
        precondition((try? c.chatBody("bad", pictures: [Data()])) == nil)
        precondition(
          (try? c.chatBody("large", pictures: Array(repeating: image, count: 13))) == nil)
        let reply = try await c.chat("review", pictures: [image])
        precondition(reply == "test")
        print("Reviewed frame request OK", a.id)
      }
      if let selected = VoiceService(a), a != .open {
        var opts = VoiceOptions()
        opts.service = selected
        let cue = SoundCue(kind: .speech, shot: UUID(), text: "This is a test.")
        let file = try await c.produceSound(cue, options: opts)
        precondition(file.data == Data("bytes".utf8) && file.ext == "mp3")
        if a == .eleven {
          opts.externalEffects = true
          var fx = cue
          fx.kind = .effect
          fx.text = "Wind"
          let result = try await c.produceSound(fx, options: opts)
          precondition(result.data == file.data)
        }
      }
      if a == .open {
        let path = URL(fileURLWithPath: "work/testtone.wav")
        let (text, cues) = try await c.transcribe(path, words: true)
        precondition(text == "hello" && cues.count == 1)
        do {
          _ = try await c.request("https://denied.invalid/")
          fatalError("Expected error")
        } catch { precondition(!error.localizedDescription.contains("fake")) }
      }
      print("Mock interface OK", a.id)
    }
  }
}
