/// Keeps asynchronous UI work from an old sign-in from affecting a new one.
/// Not an authorization mechanism: the server still decides access.
class AuthWorkFence {
  Object _session = Object();
  Object _profile = Object();

  Object get session => _session;
  bool ownsSession(Object ticket) => identical(ticket, _session);

  Object beginProfileRead() => _profile = Object();

  bool ownsProfileRead(Object sessionTicket, Object profileTicket) =>
      ownsSession(sessionTicket) && identical(profileTicket, _profile);

  void invalidateProfileReads() => _profile = Object();

  void rotateSession() {
    _session = Object();
    invalidateProfileReads();
  }
}
