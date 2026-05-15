import { useState } from "react";
import { sendMessage } from "./api";


const GOOD_TEMPLATE = JSON.stringify(
  { messageId: "msg-001", status: "good", data: "Hello from frontend" },
  null, 2
);
const BAD_TEMPLATE = JSON.stringify(
  { messageId: "msg-401", status: "bad", data: "This is a bad message" },
  null, 2
);



export default function App() {
  const [json, setJson] = useState(GOOD_TEMPLATE);
  const [status, setStatus] = useState<"idle"|"loading"|"ok"|"error">("idle");
  const [errMsg, setErrMsg] = useState("");

  async function handleSend() {
    try {
      setStatus("loading");
      setErrMsg("");
      const parsed = JSON.parse(json); 
      await sendMessage(parsed);
      setStatus("ok");
    } catch (e: any) {
      setStatus("error");
      setErrMsg(e.message);
    }
  }

  return (
   
    <div style={{ maxWidth: 600, margin: "60px auto", fontFamily: "sans-serif", padding: "0 16px" }}>
      <h1 style={{ fontSize: 22, marginBottom: 4 }}>SQS Message Sender</h1>
      <p style={{ color: "#666", marginBottom: 24 }}>
        Paste a JSON message below and send it to the queue.
      </p>

      {/* Quick-fill buttons */}
      <div style={{ display: "flex", gap: 8, marginBottom: 12 }}>
        <button onClick={() => setJson(GOOD_TEMPLATE)}>Load good message</button>
        <button onClick={() => setJson(BAD_TEMPLATE)}>Load bad message</button>
      </div>

      <textarea
        value={json}
        onChange={(e) => setJson(e.target.value)}
        rows={10}
        style={{ width: "100%", fontFamily: "monospace", fontSize: 13, padding: 12,
                 border: "1px solid #ccc", borderRadius: 6, boxSizing: "border-box" }}
      />

      <button
        onClick={handleSend}
        disabled={status === "loading"}
        style={{ marginTop: 12, padding: "10px 24px", background: "#0066cc",
                 color: "#fff", border: "none", borderRadius: 6, cursor: "pointer" }}
      >
        {status === "loading" ? "Sending..." : "Send to SQS"}
      </button>

      {status === "ok"    && <p style={{ color: "green",  marginTop: 12 }}>✓ Message sent successfully!</p>}
      {status === "error" && <p style={{ color: "red",    marginTop: 12 }}>✗ Error: {errMsg}</p>}
    </div>
  );
}