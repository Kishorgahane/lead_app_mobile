import 'dart:async';

class FollowUpEvent {
  final int enquiryId;
  final String uiStatus;
  FollowUpEvent(this.enquiryId, this.uiStatus);
}

class FollowUpBus {
  static final _controller = StreamController<FollowUpEvent>.broadcast();
  static Stream<FollowUpEvent> get stream => _controller.stream;
  static void emit(FollowUpEvent e) => _controller.add(e);
}
