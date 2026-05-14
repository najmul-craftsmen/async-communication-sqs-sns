const API_URL = import.meta.env.VITE_API_URL!;

export async function sendMessage(payload: object): Promise<void> {
  const res = await fetch(`${API_URL}/send`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(payload),
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
}
