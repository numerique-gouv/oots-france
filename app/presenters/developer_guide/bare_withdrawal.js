// The evidence OOTS-France holds twenty-four hours, delivered or not, and hands
// over at every call until then: under a call token without `exchange`, the
// server's own.
async function retrieve(exchange) {
  const response = await fetch(`${OOTS}/api/v1/evidence_requests/${encodeURIComponent(exchange)}/document`, {
    headers: { Authorization: `Bearer ${await callToken()}` },
    signal: AbortSignal.timeout(TIMEOUT),
  })
  if (response.status !== 200) {
    const body = await response.json().catch(() => null)
    throw new Error(`récupération refusée : ${response.status} ${body?.code ?? ''}`)
  }
  return { format: response.headers.get('content-type'), content: Buffer.from(await response.arrayBuffer()) }
}
