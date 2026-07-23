// ignore_for_file: library_prefixes, use_build_context_synchronously

import 'dart:async';
import 'dart:convert';
import 'package:agencies_app/view/animations/snackbar_animations/awesome_snackbar_animation.dart';
import 'package:agencies_app/model/active_agencies.dart';
import 'package:agencies_app/helper/classes/modal_bottom_sheet.dart';
import 'package:agencies_app/model/active_rescue_users.dart';
import 'package:agencies_app/view_model/providers/agencydetails_providers.dart';
import 'package:agencies_app/view_model/providers/location_provider.dart';
import 'package:agencies_app/widget/buttons/back_navigation_button.dart';
import 'package:agencies_app/widget/buttons/custom_elevated_button.dart';
import 'package:agencies_app/widget/circular_progress_indicator/custom_circular_progress_indicator.dart';
import 'package:agencies_app/widget/text/text_widget.dart';
import 'package:animate_do/animate_do.dart';
import 'package:awesome_snackbar_content/awesome_snackbar_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as IO;

class RescueMapScreen extends ConsumerStatefulWidget {
  const RescueMapScreen({
    super.key,
  });

  @override
  ConsumerState<RescueMapScreen> createState() => _RescueMapScreenState();
}

class _RescueMapScreenState extends ConsumerState<RescueMapScreen> {
  ModalBottomSheet modalBottomSheet = ModalBottomSheet();

  late IO.Socket socket;
  late String token;
  late Widget activeButtonWidget;

  StreamSubscription<Position>? positionStreamSubscription;
  late bool isRescueOnGoing;
  String? rescueId;

  late List<double> latLng;
  List<LiveAgencies> liveAgencies = [];
  List<LiveRescueUsers> liveRescueUsers = [];
  bool _socketListenersRegistered = false;

  @override
  void initState() {
    super.initState();
    getRescueDetailsLocal();
    connectSocket();
  }

  void getRescueDetailsLocal() {
    if (mounted) {
      isRescueOnGoing = ref.read(isRescueOperationOnGoingProvider);
      rescueId = ref.read(rescueOperationIdProvider);

      activeButtonWidget = CustomTextWidget(
        text: 'Stop Operation'.toUpperCase(),
        fontWeight: FontWeight.bold,
        fontSize: 16,
        color: Colors.white,
      );
    }
  }

  @override
  void dispose() {
    super.dispose();
    if (positionStreamSubscription != null) {
      positionStreamSubscription!.cancel();
    }
    disconnectSocket();
  }

  // <------------------------ <Socket Implementation> ------------------------>

  void disconnectSocket() async {
    socket.disconnect();
    socket.dispose();
    socket.onDisconnect((data) {
      debugPrint("Socket Dissconnected");
    });
  }

  void connectSocket() {
    if (mounted) {
      token = ref.read(tokenProvider);
    }
    var baseUrl = dotenv.get("BASE_URL");
    socket = IO.io(baseUrl, <String, dynamic>{
      'transports': ['websocket'],
      'autoConnect': false,
      'extraHeaders': {'Authorization': 'Bearer $token'}
    });
    // gets and sends details for intial connect
    socket.connect();
    socket.onConnect((data) async {
      debugPrint("Socket Connected");
      // Wired up on every (re)connect but only registers listeners once
      // (see [listenSocketOn]), so live tracking doesn't depend on the
      // initial data fetch succeeding, and a reconnect never double-registers.
      listenSocketOn();
      initialConnectSendGetDetails();
    });
    socket.onConnectError((data) {
      debugPrint("Socket connect error: $data");
    });
    socket.onConnectTimeout((data) {
      debugPrint("Socket connect timeout: $data");
    });
    socket.onError((data) {
      debugPrint("Socket error: $data");
    });
  }

  Future<void> initialConnectSendGetDetails() async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      debugPrint("Location permission denied");
    } else {
      try {
        Position currentPosition = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        ).timeout(const Duration(seconds: 15));

        if (mounted) {
          ref.read(deviceLocationProvider.notifier).state = [
            currentPosition.latitude,
            currentPosition.longitude
          ];
          debugPrint(
              "Initial lat ${currentPosition.latitude} and lng: ${currentPosition.longitude}");
          emitLocationUpdate(
              currentPosition.latitude, currentPosition.longitude);
        }
      } catch (e) {
        debugPrint("Could not get current position for initial connect: $e");
      }
    }

    // Runs regardless of whether the position fetch above succeeded, so a
    // GPS hiccup doesn't also block loading the currently active agencies
    // and rescue users on the map.
    getInitialConnectAgenciesUsersLocation();
  }

  void emitLocationUpdate(double latitude, double longitude) {
    socket.emit('agencyLocationUpdate', {'lat': latitude, 'lng': longitude});
  }

  Future<void> getInitialConnectAgenciesUsersLocation() async {
    var baseUrl = dotenv.get("BASE_URL");

    try {
      var response = await http.get(
        Uri.parse(
          "$baseUrl/api/rescueops/initialconnect/${latLng[0]}/${latLng[1]}",
        ),
        headers: {"Authorization": "Bearer $token"},
      ).timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        var jsonResponse = jsonDecode(response.body);

        final initialAgencies = jsonResponse["agencies"];
        final initialUsers = jsonResponse["users"];
        debugPrint(
            "Got initial connect agency & users: \n ${jsonResponse.toString()}");

        for (var liveAgency in initialAgencies) {
          liveAgencies.add(LiveAgencies.fromJson(liveAgency));
        }

        for (var liveUsers in initialUsers) {
          liveRescueUsers.add(LiveRescueUsers.fromJson(liveUsers));
        }

        if (mounted) {
          setState(() {});
        }
      }
    } catch (error) {
      debugPrint(
          "Error while fetching intial connect agencies and user ${error.toString()}");
    }

    return;
  }

  void listenSocketOn() {
    if (_socketListenersRegistered) return;
    _socketListenersRegistered = true;

    socket.on("agencyLocationUpdate", (data) {
      if (mounted) {
        debugPrint("Got agency");
        debugPrint(data.toString());
        bool isPlotted = false;
        for (int i = 0; i < liveAgencies.length; i++) {
          if (liveAgencies[i].agencyId == data["agencyId"]) {
            liveAgencies[i].lat = (data["lat"] as num?)?.toDouble();
            liveAgencies[i].lng = (data["lng"] as num?)?.toDouble();
            liveAgencies[i].rescueOpsName = data[""];
            isPlotted = true;
          }
        }
        setState(() {
          if (!isPlotted) {
            liveAgencies.add(LiveAgencies.fromJson(data));
          }
        });
      }
    });

    socket.on("userLocationUpdate", (data) {
      if (mounted) {
        debugPrint("Got User");
        debugPrint(data.toString());
        bool isPlotted = false;
        for (int i = 0; i < liveRescueUsers.length; i++) {
          if (liveRescueUsers[i].userId == data["userId"]) {
            liveRescueUsers[i].lat = (data["lat"] as num?)?.toDouble();
            liveRescueUsers[i].lng = (data["lng"] as num?)?.toDouble();
            isPlotted = true;
          }
        }
        setState(() {
          if (!isPlotted) {
            liveRescueUsers.add(LiveRescueUsers.fromJson(data));
          }
        });
      }
    });

    socket.on("disconnected", (disconnectedAgencyId) {
      debugPrint("Agency id disconnected $disconnectedAgencyId");

      if (mounted) {
        bool foundInAgencies = false;
        for (int i = 0; i < liveAgencies.length; i++) {
          if (liveAgencies[i].agencyId == disconnectedAgencyId) {
            liveAgencies.remove(liveAgencies[i]);
            foundInAgencies = true;
            break;
          }
        }
        if (!foundInAgencies) {
          for (int i = 0; i < liveRescueUsers.length; i++) {
            if (liveRescueUsers[i].userId == disconnectedAgencyId) {
              liveRescueUsers.remove(liveRescueUsers[i]);
              break;
            }
          }
        }
        setState(() {});
      }
    });

    startTrackingLocation();
  }

  void startTrackingLocation() async {
    LocationPermission permission = await geo.Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await geo.Geolocator.requestPermission();
    }

    if (permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse) {
      geo.LocationSettings locationSettings = const geo.LocationSettings(
        accuracy: geo.LocationAccuracy.high,
        distanceFilter: 10,
      );
      positionStreamSubscription = geo.Geolocator.getPositionStream(
        locationSettings: locationSettings,
      ).listen((Position position) {
        if (mounted) {
          ref.read(deviceLocationProvider.notifier).state = [
            position.latitude,
            position.longitude
          ];
          emitLocationUpdate(position.latitude, position.longitude);
        }
      });
    } else {
      debugPrint("Location permission denied - cannot track location.");
    }
  }

  // <------------------------ </Socket Implementation> ------------------------>

  // void initialEmitLocationUpdate(double latitude, double longitude) {
  //   socket.emit('initialConnect', {'lat': latitude, 'lng': longitude});
  // }

  // void onIntialConnectReceiveNearbyAgenciesUsers() {
  //   debugPrint("initial connect onIntialConnectReceiveNearbyAgenciesUsers");
  //   socket.on("initialConnectReceiveNearbyUsers", (initialConnectUsers) {
  //     if (mounted) {
  //       debugPrint("Got initial connect Users");
  //       debugPrint(initialConnectUsers.toString());
  //       for (var liveAgency in initialConnectUsers) {
  //         liveRescueUsers.add(LiveRescueUsers.fromJson(liveAgency));
  //       }
  //       setState(() {});
  //     }
  //   });

  //   socket.on("initialConnectReceiveNearbyAgencies", (initialConnectAgencies) {
  //     if (mounted) {
  //       debugPrint("Got initial connect agency");
  //       debugPrint(initialConnectAgencies.toString());
  //       for (var liveAgency in initialConnectAgencies) {
  //         liveAgencies.add(LiveAgencies.fromJson(liveAgency));
  //       }
  //       setState(() {});
  //     }
  //   });

  //   listenSocketOn();
  // }

  void openModalBottomSheet(
      {LiveAgencies? liveAgency, LiveRescueUsers? liveRescueUsers}) {
    modalBottomSheet.openModal(
      context: context,
      widget: liveAgency != null
          ? markerPointDetails(liveAgency: liveAgency)
          : markerPointUsersDetails(liveRescueUsers: liveRescueUsers!),
    );
  }

  Future<void> launchPhoneDial({required int phoneNo}) async {
    final Uri url = Uri(
      scheme: 'tel',
      path: phoneNo.toString(),
    );
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    } else {
      debugPrint("Cannot launch phoneCall url");
    }
  }

  void stopRescueOperation({required String rescueOpsId}) async {
    setState(() {
      activeButtonWidget = const CustomCircularProgressIndicator();
    });

    var baseUrl = dotenv.get("BASE_URL");

    var response = await http.put(
      Uri.parse('$baseUrl/api/rescueops/agency/stop/$rescueOpsId'),
      headers: {"Authorization": "Bearer $token"},
    );

    if (response.statusCode == 200) {
      if (mounted) {
        ref.read(isRescueOperationOnGoingProvider.notifier).state = false;
        ref.read(rescueOperationIdProvider.notifier).state = null;
      }
      String serverMessage = jsonDecode(response.body)['message'];

      Navigator.of(context).pop();

      showAwesomeSnackBarAnimation(
        context: context,
        title: "Rescue Operation!!",
        message: serverMessage,
        contentType: ContentType.help,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (mounted) {
      latLng = ref.watch(deviceLocationProvider);
    }
    return Scaffold(
      body: FadeInUp(
        duration: const Duration(milliseconds: 500),
        child: Stack(
          children: [
            FlutterMap(
              options: MapOptions(
                initialCenter: LatLng(latLng[0], latLng[1]),
                initialZoom: 12,
                interactionOptions:
                    const InteractionOptions(flags: InteractiveFlag.all),
              ),
              children: [
                openStreetMapTileLayer,
                MarkerLayer(
                  markers: [
                    // Marker of this device
                    Marker(
                      point: LatLng(latLng[0], latLng[1]),
                      width: 60,
                      height: 60,
                      child: Column(
                        children: [
                          Expanded(
                            child: Image.asset(
                                "assets/images/rescue_map/selfAgency.PNG"),
                          ),
                          const CustomTextWidget(
                            text: "Me",
                            fontSize: 12,
                            color: Colors.black,
                          ),
                        ],
                      ),
                    ),

                    // Entries with missing coordinates are skipped here
                    // instead of crashing the whole marker list on `!`.
                    for (var liveAgency in liveAgencies)
                      if (liveAgency.lat != null && liveAgency.lng != null)
                        Marker(
                          point: LatLng(liveAgency.lat!, liveAgency.lng!),
                          width: 60,
                          height: 60,
                          child: GestureDetector(
                            onTap: () {
                              openModalBottomSheet(liveAgency: liveAgency);
                            },
                            child: Column(
                              children: [
                                Expanded(
                                  child: Image.asset(
                                    liveAgency.rescueOpsName == null
                                        ? "assets/images/rescue_map/agencySpying.PNG"
                                        : "assets/images/rescue_map/agencyRescuing.PNG",
                                  ),
                                ),
                                Flexible(
                                  child: CustomTextWidget(
                                    text: liveAgency.agencyName ?? "",
                                    fontSize: 12,
                                    color: Colors.black,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                    for (var liveUser in liveRescueUsers)
                      // if (liveUser.isInDanger!)
                      if (liveUser.lat != null && liveUser.lng != null)
                        Marker(
                          point: LatLng(liveUser.lat!, liveUser.lng!),
                          width: 100,
                          height: 100,
                          child: GestureDetector(
                            onTap: () {
                              openModalBottomSheet(liveRescueUsers: liveUser);
                            },
                            child: Column(
                              children: [
                                Expanded(
                                  child: Image.asset(
                                    "assets/images/rescue_map/userDanger.PNG",
                                  ),
                                ),
                                Flexible(
                                  child: CustomTextWidget(
                                    text: liveUser.userName ?? "",
                                    fontSize: 12,
                                    color: Colors.black,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                  ],
                ),
                RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution(
                      '© OpenStreetMap contributors',
                      onTap: () => launchUrl(
                        Uri.parse('https://www.openstreetmap.org/copyright'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (isRescueOnGoing)
              Positioned(
                bottom: MediaQuery.of(context).padding.bottom + 10,
                left: 0,
                right: 0,
                child: ManageElevatedButton(
                  childWidget: activeButtonWidget,
                  onPressed: () {
                    stopRescueOperation(rescueOpsId: rescueId!);
                  },
                  isButtonEnabled: true,
                ),
              ),
            Positioned(
              top: MediaQuery.of(context).padding.top + 10,
              right: 10,
              child: const BackNavigationButton(
                text: "back",
                outlinedColor: Color.fromARGB(185, 30, 35, 44),
                textColor: Color.fromARGB(232, 30, 35, 44),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget markerPointUsersDetails({required LiveRescueUsers liveRescueUsers}) {
    return Padding(
      padding: const EdgeInsets.only(
        top: 15,
        left: 12,
        right: 12,
        bottom: 5,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Users Details',
            style: GoogleFonts.mulish().copyWith(
              fontWeight: FontWeight.bold,
              color: Colors.red,
              fontSize: 21,
            ),
          ),
          const SizedBox(
            height: 10,
          ),
          SingleChildScrollView(
            child: SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'User Name'.toUpperCase(),
                        style: GoogleFonts.mulish().copyWith(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        liveRescueUsers.userName!,
                        style: GoogleFonts.mulish().copyWith(
                          fontWeight: FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(
                    height: 8,
                  ),
                  if (liveRescueUsers.rescueReason != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Reason To Rescue'.toUpperCase(),
                          style: GoogleFonts.mulish().copyWith(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          liveRescueUsers.rescueReason!,
                          style: GoogleFonts.mulish().copyWith(
                            fontWeight: FontWeight.w500,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget markerPointDetails({required LiveAgencies liveAgency}) {
    return Padding(
      padding: const EdgeInsets.only(
        top: 15,
        left: 12,
        right: 12,
        bottom: 5,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            liveAgency.rescueOpsName == null
                ? 'Agency Details'
                : 'Rescue Operation Started',
            style: GoogleFonts.mulish().copyWith(
              fontWeight: FontWeight.bold,
              color:
                  liveAgency.rescueOpsName == null ? Colors.blue : Colors.green,
              fontSize: 21,
            ),
          ),
          const SizedBox(
            height: 10,
          ),
          SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Agency Name'.toUpperCase(),
                      style: GoogleFonts.mulish().copyWith(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      liveAgency.agencyName!,
                      style: GoogleFonts.mulish().copyWith(
                        fontWeight: FontWeight.w500,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(
                  height: 8,
                ),

                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Representative Name'.toUpperCase(),
                      style: GoogleFonts.mulish().copyWith(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      liveAgency.representativeName!,
                      style: GoogleFonts.mulish().copyWith(
                        fontWeight: FontWeight.w500,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                if (liveAgency.rescueOpsName != null)
                  const SizedBox(
                    height: 8,
                  ),
                if (liveAgency.rescueOpsName != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rescue Operation Name'.toUpperCase(),
                        style: GoogleFonts.mulish().copyWith(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        liveAgency.rescueOpsName!,
                        style: GoogleFonts.mulish().copyWith(
                          fontWeight: FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                if (liveAgency.rescueOpsName != null)
                  const SizedBox(
                    height: 8,
                  ),
                if (liveAgency.rescueOpsDescription != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Description'.toUpperCase(),
                        style: GoogleFonts.mulish().copyWith(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        liveAgency.rescueOpsDescription!,
                        style: GoogleFonts.mulish().copyWith(
                          fontWeight: FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                if (liveAgency.rescueOpsName != null)
                  const SizedBox(
                    height: 8,
                  ),
                if (liveAgency.rescueTeamSize != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rescue Team Size'.toUpperCase(),
                        style: GoogleFonts.mulish().copyWith(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        liveAgency.rescueTeamSize!.toString(),
                        style: GoogleFonts.mulish().copyWith(
                          fontWeight: FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                if (liveAgency.rescueOpsName != null)
                  const SizedBox(
                    height: 8,
                  ),

                Row(
                  children: [
                    const Icon(
                      Icons.star_border_outlined,
                      size: 30,
                      color: Colors.blue,
                    ),
                    const SizedBox(
                      width: 11,
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Agency Phone'.toUpperCase(),
                          style: GoogleFonts.mulish().copyWith(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          liveAgency.phoneNumber.toString(),
                          style: GoogleFonts.mulish().copyWith(
                            fontWeight: FontWeight.w500,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                // const Divider(thickness: 0.2),
                const SizedBox(
                  height: 50,
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 20, top: 10),
                    child: SizedBox(
                      width: 200,
                      height: 40,
                      child: ElevatedButton(
                        onPressed: () async {
                          await launchPhoneDial(
                            phoneNo: liveAgency.phoneNumber!,
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          foregroundColor:
                              Theme.of(context).colorScheme.primary,
                          backgroundColor: const Color(0xff1E232C),
                        ),
                        child: const Text(
                          'CALL',
                          style: TextStyle(fontSize: 16),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// tile.openstreetmap.org is meant for low-volume/personal use — OSM's own
// tile usage policy (operations.osmfoundation.org/policies/tiles) blocks
// distributed apps that generate meaningful traffic, regardless of
// User-Agent. CartoDB's free basemap tiles (rendered from the same OSM data)
// explicitly permit app distribution and don't require an API key.
TileLayer get openStreetMapTileLayer => TileLayer(
      urlTemplate:
          'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png',
      subdomains: const ['a', 'b', 'c', 'd'],
      userAgentPackageName: 'com.lifeguardian.agencies',
    );
