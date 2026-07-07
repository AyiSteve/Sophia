/// Purpose: Text + attachment input row at the bottom of the chat screen.
/// Responsibilities: Manage the text field and an optional attachment (photo,
/// video, camera, or file); emit both on submit. Images are downscaled for
/// vision; videos/files are referenced by path for Sophie to act on.
/// Dependencies: flutter, image_picker, file_picker, PendingAttachment.
library;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../ai/domain/pending_attachment.dart';

class ChatInputBar extends StatefulWidget {
  const ChatInputBar({super.key, required this.onSend});

  /// Called with the trimmed text and an optional attachment on submit.
  final void Function(String text, PendingAttachment? attachment) onSend;

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final TextEditingController _controller = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  PendingAttachment? _attachment;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        imageQuality: 80,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final isPng = file.name.toLowerCase().endsWith('.png');
      _set(PendingAttachment(
        path: file.path,
        name: file.name,
        mime: isPng ? 'image/png' : 'image/jpeg',
        isImage: true,
        imageBytes: bytes,
      ));
    } catch (_) {
      _error('Could not attach that image.');
    }
  }

  Future<void> _pickVideo() async {
    try {
      final file = await _picker.pickVideo(source: ImageSource.gallery);
      if (file == null) return;
      _set(PendingAttachment(
        path: file.path,
        name: file.name,
        mime: file.name.toLowerCase().endsWith('.mov')
            ? 'video/quicktime'
            : 'video/mp4',
        isImage: false,
      ));
    } catch (_) {
      _error('Could not attach that video.');
    }
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.pickFiles();
      final picked = result?.files.single;
      if (picked?.path == null) return;
      _set(PendingAttachment(
        path: picked!.path!,
        name: picked.name,
        mime: 'application/octet-stream',
        isImage: false,
      ));
    } catch (_) {
      _error('Could not attach that file.');
    }
  }

  void _set(PendingAttachment a) => setState(() => _attachment = a);

  void _error(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _showAttachSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (icon, label, action) in [
              (Icons.photo_library, 'Photo from library',
                  () => _pickImage(ImageSource.gallery)),
              (Icons.photo_camera, 'Take a photo',
                  () => _pickImage(ImageSource.camera)),
              (Icons.video_library, 'Video from library', _pickVideo),
              (Icons.insert_drive_file, 'Choose a file', _pickFile),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  action();
                },
              ),
          ],
        ),
      ),
    );
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty && _attachment == null) return;
    widget.onSend(text, _attachment);
    _controller.clear();
    setState(() => _attachment = null);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_attachment != null) _attachmentPreview(_attachment!),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Attach',
                  icon: const Icon(Icons.attach_file),
                  onPressed: _showAttachSheet,
                ),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      hintText: 'Message Sophie…',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _submit,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _attachmentPreview(PendingAttachment a) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 0, 0),
        child: Stack(
          children: [
            if (a.isImage && a.imageBytes != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(a.imageBytes!,
                    width: 72, height: 72, fit: BoxFit.cover),
              )
            else
              Container(
                width: 200,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(a.mime.startsWith('video/')
                        ? Icons.movie
                        : Icons.insert_drive_file),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(a.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
            Positioned(
              right: 0,
              top: 0,
              child: GestureDetector(
                onTap: () => setState(() => _attachment = null),
                child: const CircleAvatar(
                  radius: 11,
                  backgroundColor: Colors.black54,
                  child: Icon(Icons.close, size: 14, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
