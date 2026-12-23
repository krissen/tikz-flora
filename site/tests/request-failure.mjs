// What a failed request says, or null when the page cancelled a picture
// itself. A picture replaced before it has arrived (the mixer's text image,
// when the next layout is chosen) ends as ERR_ABORTED: over a network that
// is ordinary, and nothing is missing. The exception is for pictures only:
// a script stopped or a link that turns into a download ends the same way.
// Whatever else the site cuts off (stopping the margin garden ends its
// workers) still fails a test. A refused or dropped request has another
// error, and a missing file answers with a 404, which the tests watch for
// on its own.
export function requestFailure(request) {
  const why = request.failure()?.errorText ?? "";
  const type = request.resourceType();
  return why === "net::ERR_ABORTED" && type === "image" ? null : `request failed: ${type} ${request.url()} ${why}`;
}
