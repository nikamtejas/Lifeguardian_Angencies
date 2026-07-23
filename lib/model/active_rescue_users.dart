class LiveRescueUsers {
  double? lat;
  double? lng;
  String? userId;
  String? userName;
  int? phoneNumber;
  bool? isInDanger;
  String? rescueReason;

  LiveRescueUsers({
    this.lat,
    this.lng,
    this.userId,
    this.userName,
    this.phoneNumber,
    this.isInDanger,
    this.rescueReason,
  });

  LiveRescueUsers.fromJson(Map<String, dynamic> json) {
    // lat/lng arrive as `num` — a whole-number coordinate decodes as `int`,
    // which throws if assigned straight to a `double?` field.
    lat = (json['lat'] as num?)?.toDouble();
    lng = (json['lng'] as num?)?.toDouble();
    userId = json['userId'];
    userName = json['userName'];
    phoneNumber = json['phoneNumber'];
    isInDanger = json['isInDanger'];
    rescueReason = json['rescueReason'];
  }
}
