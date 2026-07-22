import 'dart:convert';

import 'package:agencies_app/helper/constants/api_keys.dart';
import 'package:agencies_app/helper/functions/get_locality.dart';
import 'package:agencies_app/model/alert_history.dart';
import 'package:agencies_app/model/event_history.dart';
import 'package:agencies_app/model/operation_history.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class HistoryApi {
  static String baseUrl = ApiKeys.baseUrl;

  Future<List<AlertHistory>> getAlertHistoryData(
      {required String token}) async {
    List<AlertHistory> data = [];

    try {
      var response = await http
          .get(
            Uri.parse('$baseUrl/api/history/agency/alerts'),
            headers: {
              "Content-Type": "application/json",
              'Authorization': 'Bearer $token'
            },
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        var jsonResponse = jsonDecode(response.body);
        for (var jsonData in jsonResponse) {
          data.add(AlertHistory.fromJson(jsonData));
        }
        // Reverse-geocode every item in parallel instead of one at a time —
        // with a long list this was previously a serial chain of network
        // calls that scaled linearly with the number of items.
        await Future.wait([
          for (final item in data)
            getLocality(
              lat: item.alertLocation!.coordinates![1],
              lng: item.alertLocation!.coordinates![0],
            ).then((locality) => item.locality = locality),
        ]);
      }
    } catch (e) {
      debugPrint("Error fetching alert history: $e");
    }

    return data;
  }

  Future<List<RescueOperationHistory>> getOperationHistoryData(
      {required String token}) async {
    List<RescueOperationHistory> data = [];

    try {
      var response = await http
          .get(
            Uri.parse('$baseUrl/api/history/agency/operations'),
            headers: {
              "Content-Type": "application/json",
              'Authorization': 'Bearer $token'
            },
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        var jsonResponse = jsonDecode(response.body);

        for (var jsonData in jsonResponse) {
          data.add(RescueOperationHistory.fromJson(jsonData));
        }
        await Future.wait([
          for (final item in data)
            getLocality(
              lat: item.agencyLocation!.coordinates![1],
              lng: item.agencyLocation!.coordinates![0],
            ).then((locality) => item.locality = locality),
        ]);
      }
    } catch (e) {
      debugPrint("Error fetching operation history: $e");
    }

    return data;
  }

  Future<List<EventHistory>> getEventHistoryData(
      {required String token}) async {
    List<EventHistory> data = [];

    try {
      var response = await http
          .get(
            Uri.parse('$baseUrl/api/history/agency/events'),
            headers: {
              "Content-Type": "application/json",
              'Authorization': 'Bearer $token'
            },
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        var jsonResponse = jsonDecode(response.body);

        for (var jsonData in jsonResponse) {
          data.add(EventHistory.fromJson(jsonData));
        }
        await Future.wait([
          for (final item in data)
            getLocality(
              lat: item.location!.coordinates![1],
              lng: item.location!.coordinates![0],
            ).then((locality) => item.locality = locality),
        ]);
      }
    } catch (e) {
      debugPrint("Error fetching event history: $e");
    }

    return data;
  }
}
