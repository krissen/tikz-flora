// What a failed request says, or null when the page itself cancelled it.
// A picture replaced before it has arrived (the mixer's text image, when
// the next layout is chosen) ends as ERR_ABORTED: over a network that is
// ordinary, and nothing is missing. A refused, dropped or blocked request
// has another error, and a missing file answers with a 404, which the
// tests watch for on its own.
export function requestFailure(request) {
  const why = request.failure()?.errorText ?? "";
  return why === "net::ERR_ABORTED" ? null : `request failed: ${request.url()} ${why}`;
}
