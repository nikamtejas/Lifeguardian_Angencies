// ignore_for_file: use_build_context_synchronously
import 'dart:convert';
import 'dart:io';
import 'package:agencies_app/view_model/providers/agencydetails_providers.dart';
import 'package:agencies_app/widget/dialogs/logout_dialog.dart';
import 'package:agencies_app/widget/text/text_widget.dart';
import 'package:agencies_app/widget/text/custom_lifeguardian_tag.dart';
import 'package:agencies_app/widget/dividers/horizontal_divider.dart';
import 'package:animate_do/animate_do.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsWidget extends ConsumerStatefulWidget {
  const SettingsWidget({
    super.key,
    required this.logoutUser,
  });
  final void Function() logoutUser;

  @override
  ConsumerState<SettingsWidget> createState() => _SettingsWidgetState();
}

class _SettingsWidgetState extends ConsumerState<SettingsWidget> {
  final ImagePicker _picker = ImagePicker();
  XFile? _pickedImage;
  bool _isUploadingPhoto = false;
  late SharedPreferences prefs;

  Future<XFile?> pickImageFromGallery() async {
    final XFile? image = await _picker.pickImage(
      source: ImageSource.gallery,
    );
    return image;
  }

  Future<void> uploadProfilePhoto(XFile image) async {
    setState(() => _isUploadingPhoto = true);
    try {
      final token = ref.read(tokenProvider);
      final baseUrl = dotenv.get("BASE_URL");
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/api/agency/profile-photo'),
      );
      request.headers['Authorization'] = 'Bearer $token';
      request.files.add(await http.MultipartFile.fromPath('photo', image.path));

      final streamedResponse =
          await request.send().timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final jsonResponse = jsonDecode(response.body);
        final photoUrl = jsonResponse['photo']?['url'] as String?;
        ref.read(profilePhotoUrlProvider.notifier).state = photoUrl;
      } else {
        debugPrint(
            "Failed to upload profile photo: ${response.statusCode} ${response.body}");
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Couldn't upload the photo. Please try again."),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint("Error uploading profile photo: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Couldn't upload the photo. Please try again."),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    String? userName = ref.watch(agencyNameProvider);
    _pickedImage = ref.watch(profileImageProvider);
    final photoUrl = ref.watch(profilePhotoUrlProvider);
    final ImageProvider avatarImage;
    if (_pickedImage != null) {
      avatarImage = FileImage(File(_pickedImage!.path));
    } else if (photoUrl != null) {
      avatarImage = NetworkImage(photoUrl);
    } else {
      avatarImage = const AssetImage('assets/images/no-profile-photo.jpeg');
    }
    final avatarRadius =
        (MediaQuery.of(context).size.width * 0.22).clamp(50.0, 100.0);

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: SingleChildScrollView(
        child: FadeInUp(
          duration: const Duration(milliseconds: 500),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  CustomTextWidget(
                    text: "Settings",
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                  ),
                ],
              ),
              const SizedBox(
                height: 21,
              ),
              SizedBox(
                width: double.infinity,
                child: Card(
                  elevation: 3,
                  color: Theme.of(context).colorScheme.primary,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 30,
                      horizontal: 20,
                    ),
                    child: Column(
                      children: [
                        GestureDetector(
                          onTap: () {
                            showDialog(
                              context: context,
                              builder: (context) {
                                return FadeInUp(
                                  duration: const Duration(milliseconds: 500),
                                  child: AlertDialog(
                                    backgroundColor: Colors.transparent,
                                    elevation: 0,
                                    contentPadding: EdgeInsets.zero,
                                    content: ClipOval(
                                      child: SizedBox(
                                        width: 250,
                                        height: 250,
                                        child: Image(
                                          image: avatarImage,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              CircleAvatar(
                                radius: avatarRadius,
                                backgroundImage: avatarImage,
                                onBackgroundImageError: (error, stack) {
                                  debugPrint(
                                      "Failed to load profile photo: $error");
                                },
                              ),
                              if (_isUploadingPhoto)
                                CircleAvatar(
                                  radius: avatarRadius,
                                  backgroundColor:
                                      Colors.black.withValues(alpha: 0.4),
                                  child: const CircularProgressIndicator(
                                    color: Colors.white,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(
                          height: 31,
                        ),
                        CustomTextWidget(
                          text: userName ?? "Loading...",
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(
                height: 31,
              ),
              Card(
                elevation: 4,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Column(
                      children: [
                        InkWell(
                          onTap: () async {
                            final image = await pickImageFromGallery();
                            if (image == null) return;

                            // Shown immediately while the upload is in
                            // flight, so the picker feels instant.
                            ref.read(profileImageProvider.notifier).state =
                                image;
                            setState(() => _pickedImage = image);

                            await uploadProfilePhoto(image);
                          },
                          child: const Padding(
                            padding: EdgeInsets.all(8.0),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Icon(Icons.camera_alt_outlined),
                                SizedBox(
                                  width: 21,
                                ),
                                CustomTextWidget(
                                  text: 'Update Profile Photo',
                                  fontSize: 18,
                                  fontWeight: FontWeight.normal,
                                ),
                                Spacer(),
                                Icon(Icons.arrow_forward_ios_rounded),
                              ],
                            ),
                          ),
                        ),
                        const HorizontalDivider(),
                        InkWell(
                          onTap: () async {
                            final url = Uri.parse(
                                "https://lifeguardian-agencies.netlify.app/");
                            try {
                              final launched = await launchUrl(
                                url,
                                mode: LaunchMode.externalApplication,
                              );
                              if (!launched && mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                        "Couldn't open the link. Please try again."),
                                  ),
                                );
                              }
                            } catch (e) {
                              debugPrint("Error opening learn more link: $e");
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                        "Couldn't open the link. Please try again."),
                                  ),
                                );
                              }
                            }
                          },
                          child: const Padding(
                            padding: EdgeInsets.all(8.0),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Icon(Icons.help_center_rounded),
                                SizedBox(
                                  width: 21,
                                ),
                                CustomTextWidget(
                                  text: 'Learn More!',
                                  fontSize: 18,
                                  fontWeight: FontWeight.normal,
                                ),
                                Spacer(),
                                Icon(Icons.arrow_forward_ios_rounded),
                              ],
                            ),
                          ),
                        ),
                        const HorizontalDivider(),
                        InkWell(
                          onTap: () {
                            logoutDialog(
                                context: context,
                                titleText: 'Change Password?',
                                onTap: () {},
                                actionText2: 'Yes',
                                contentText:
                                    'Do you really want to reset your password');
                          },
                          child: const Padding(
                            padding: EdgeInsets.all(8.0),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Icon(Icons.lock_clock_rounded),
                                SizedBox(
                                  width: 21,
                                ),
                                CustomTextWidget(
                                  text: 'Change Password',
                                  fontSize: 18,
                                  fontWeight: FontWeight.normal,
                                ),
                                Spacer(),
                                Icon(Icons.arrow_forward_ios_rounded),
                              ],
                            ),
                          ),
                        ),
                        const HorizontalDivider(),
                        Builder(
                          builder: (shareContext) => InkWell(
                            onTap: () async {
                              String url =
                                  "https://lifeguardian-agencies.netlify.app/";
                              try {
                                // sharePositionOrigin is required on iPad —
                                // without it the share sheet silently fails
                                // to appear.
                                final box = shareContext.findRenderObject()
                                    as RenderBox?;
                                await Share.share(
                                  "Lifeguardian Agencies app for agencies \n\n$url",
                                  sharePositionOrigin: box != null
                                      ? box.localToGlobal(Offset.zero) &
                                          box.size
                                      : null,
                                );
                              } catch (e) {
                                debugPrint("Error sharing app: $e");
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                          "Couldn't open the share sheet. Please try again."),
                                    ),
                                  );
                                }
                              }
                            },
                            child: const Padding(
                              padding: EdgeInsets.all(8.0),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Icon(Icons.share_outlined),
                                SizedBox(
                                  width: 21,
                                ),
                                CustomTextWidget(
                                  text: 'Share App',
                                  fontSize: 18,
                                  fontWeight: FontWeight.normal,
                                ),
                                Spacer(),
                                Icon(Icons.arrow_forward_ios_rounded),
                              ],
                            ),
                          ),
                          ),
                        ),
                        const HorizontalDivider(),
                        InkWell(
                          onTap: () {
                            logoutDialog(
                              context: context,
                              titleText: 'Log out?',
                              contentText:
                                  'You will be logged out from your account!',
                              actionText2: 'Log Out',
                              onTap: widget.logoutUser,
                            );
                          },
                          child: const Padding(
                            padding: EdgeInsets.all(8.0),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Icon(Icons.logout_rounded),
                                SizedBox(
                                  width: 21,
                                ),
                                CustomTextWidget(
                                  text: 'Logout',
                                  fontSize: 18,
                                  fontWeight: FontWeight.normal,
                                ),
                                Spacer(),
                                Icon(Icons.arrow_forward_ios_rounded),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(
                height: 31,
              ),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CustomLifeGuardianTag(),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
