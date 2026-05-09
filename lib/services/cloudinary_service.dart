import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;
import 'dart:convert';

class CloudinaryService {
  // Replace these with your Cloudinary credentials
  static const String cloudName = 'dojfutnt5'; // Get from Cloudinary Dashboard
  static const String uploadPreset = 'rideshare'; // Create this in Cloudinary

  // You can also use unsigned upload with preset
  static const String uploadUrl = 'https://api.cloudinary.com/v1_1/$cloudName/image/upload';

  /// Upload image to Cloudinary
  static Future<String?> uploadImage(File imageFile) async {
    try {
      // Create multipart request
      var request = http.MultipartRequest('POST', Uri.parse(uploadUrl));

      // Add the image file
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          imageFile.path,
          filename: path.basename(imageFile.path),
        ),
      );

      // Add upload preset (important for unsigned uploads)
      request.fields['upload_preset'] = uploadPreset;


      // Send request
      var response = await request.send();
      var responseData = await response.stream.bytesToString();

      if (response.statusCode == 200) {
        // Parse response
        final Map<String, dynamic> result = Map.from(json.decode(responseData));
        return result['secure_url']; // or result['url'] for non-https
      } else {
        print('Cloudinary upload failed: ${response.statusCode}');
        print('Response: $responseData');
        return null;
      }
    } catch (e) {
      print('Error uploading to Cloudinary: $e');
      return null;
    }
  }

  /// Upload image with custom filename and folder
  static Future<String?> uploadImageWithOptions(
      File imageFile, {
        String? folder,
        String? publicId,
        Map<String, String>? tags,
      }) async {
    try {
      var request = http.MultipartRequest('POST', Uri.parse(uploadUrl));

      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          imageFile.path,
          filename: path.basename(imageFile.path),
        ),
      );

      request.fields['upload_preset'] = uploadPreset;

      if (folder != null) {
        request.fields['folder'] = folder;
      }

      if (publicId != null) {
        request.fields['public_id'] = publicId;
      }

      if (tags != null) {
        request.fields['tags'] = tags.values.join(',');
      }

      var response = await request.send();
      var responseData = await response.stream.bytesToString();

      if (response.statusCode == 200) {
        final Map<String, dynamic> result = Map.from(json.decode(responseData));
        return result['secure_url'];
      }
      return null;
    } catch (e) {
      print('Error: $e');
      return null;
    }
  }

// Add this import at the top
// import 'dart:convert';
}

// Add this import
