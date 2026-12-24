import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

/// Rechecks story authorization and fetches media through authenticated Storage.
class StoryMedia extends StatefulWidget {
  const StoryMedia({super.key, required this.storyId});

  final String storyId;

  @override
  State<StoryMedia> createState() => _StoryMediaState();
}

class _StoryMediaState extends State<StoryMedia> {
  late final _story = FirebaseFirestore.instance
      .collection('stories')
      .doc(widget.storyId)
      .snapshots();
  Future<Uint8List?>? _media;
  String? _url;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _story,
      builder: (context, snapshot) {
        if (snapshot.hasError || snapshot.data?.exists == false) {
          return const Center(child: Text('Story unavailable'));
        }
        final url = snapshot.data?.data()?['mediaUrl'] as String?;
        final expiresAt = snapshot.data?.data()?['expiresAt'] as Timestamp?;
        if (url == null ||
            expiresAt == null ||
            expiresAt.toDate().isBefore(DateTime.now())) {
          return const SizedBox.shrink();
        }
        if (_url != url) {
          _url = url;
          _media =
              FirebaseStorage.instance.refFromURL(url).getData(5 * 1024 * 1024);
        }
        return FutureBuilder<Uint8List?>(
          future: _media,
          builder: (context, image) {
            if (image.hasError) {
              return const Center(child: Text('Story unavailable'));
            }
            if (image.data == null) {
              return const Center(child: CircularProgressIndicator());
            }
            return Image.memory(image.data!, fit: BoxFit.cover);
          },
        );
      },
    );
  }
}
