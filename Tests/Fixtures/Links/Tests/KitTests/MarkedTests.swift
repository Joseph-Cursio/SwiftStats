import Kit; import Testing; @Test(.enabled(if: isReady())) func marked() { emit(Event(name: "m")) }
