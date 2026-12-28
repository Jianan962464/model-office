import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/conversation_repository.dart';

const maxChatAttachments = 6;
const _maxTextChars = 60000;
const _maxImageBytes = 8 * 1024 * 1024;

String _mimeFor(String name) {
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  return switch (ext) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'gif' => 'image/gif',
    'bmp' => 'image/bmp',
    'md' => 'text/markdown',
    'json' => 'application/json',
    'csv' => 'text/csv',
    _ => 'text/plain',
  };
}

bool _isImageName(String name) =>
    RegExp(r'\.(jpg|jpeg|png|webp|gif|bmp)$', caseSensitive: false)
        .hasMatch(name);

/// Pick images (gallery) or files (image/text) through the native SAF
/// channel written by tool/apply_android_branding.py — no storage
/// permission needed. Images are saved into the app documents directory
/// and referenced by path; text content is read inline (capped).
/// Returns [] on cancel; errors surface as a SnackBar.
Future<List<ChatAttachment>> pickChatAttachments(BuildContext context) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        decoration: const BoxDecoration(
            color: canvas,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Center(
              child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                      color: const Color(0xFFD7DDE7),
                      borderRadius: BorderRadius.circular(4)))),
          const SizedBox(height: 14),
          ListTile(
            leading: const Icon(CupertinoIcons.photo, color: blue),
            title: const Text('从相册选图片'),
            subtitle: const Text('图片按多模态发送给成员'),
            onTap: () => Navigator.pop(sheetContext, 'gallery'),
          ),
          ListTile(
            leading: const Icon(CupertinoIcons.doc, color: blue),
            title: const Text('选择文件（图片或文本）'),
            subtitle: const Text('文本文件内容会附带发送并标注文件名'),
            onTap: () => Navigator.pop(sheetContext, 'file'),
          ),
        ]),
      ),
    ),
  );
  if (choice == null || !context.mounted) return const [];

  void toast(String message) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  try {
    const channel = MethodChannel('modeloffice/files');
    final picked = await channel.invokeListMethod<dynamic>(
        choice == 'gallery' ? 'pickImages' : 'pickFiles');
    if (picked == null) return const [];
    final out = <ChatAttachment>[];
    for (final item in picked.take(maxChatAttachments)) {
      if (item is! Map) continue;
      final name = item['name']?.toString() ?? '附件';
      final base64Data = item['base64']?.toString() ?? '';
      if (base64Data.isEmpty) continue;
      final bytes = base64Decode(base64Data);
      if (_isImageName(name)) {
        if (bytes.length > _maxImageBytes) {
          toast('$name 太大（>8MB），已跳过，请先压缩');
          continue;
        }
        final docs = await getApplicationDocumentsDirectory();
        final dir = Directory('${docs.path}/attachments');
        await dir.create(recursive: true);
        final safeName = name.replaceAll(RegExp(r'[^\w.\-]'), '_');
        final file = File(
            '${dir.path}/${DateTime.now().microsecondsSinceEpoch}_$safeName');
        await file.writeAsBytes(bytes, flush: true);
        out.add(ChatAttachment(
            name: name, mime: _mimeFor(name), isImage: true, path: file.path));
      } else {
        if (bytes.contains(0)) {
          toast('$name 不是文本文件，已跳过');
          continue;
        }
        var text = utf8.decode(bytes, allowMalformed: true);
        if (text.length > _maxTextChars) {
          text = '${text.substring(0, _maxTextChars)}\n…（文件过长，已截断）';
          toast('$name 过长，已截断后发送');
        }
        out.add(ChatAttachment(
            name: name,
            mime: _mimeFor(name),
            isImage: false,
            textContent: text));
      }
    }
    return out;
  } on PlatformException catch (error) {
    toast(error.message ?? '选择附件失败，请重试');
    return const [];
  } catch (_) {
    toast('选择附件失败，请重试');
    return const [];
  }
}

/// Pending attachments above the input capsule: thumbnails / file chips,
/// each removable before sending.
class PendingAttachmentsRow extends StatelessWidget {
  const PendingAttachmentsRow(
      {super.key, required this.attachments, required this.onRemove});
  final List<ChatAttachment> attachments;
  final void Function(int index) onRemove;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 64,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          itemCount: attachments.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final attachment = attachments[index];
            return Stack(clipBehavior: Clip.none, children: [
              Container(
                width: attachment.isImage ? 56 : 132,
                height: 56,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F3F6),
                  borderRadius: BorderRadius.circular(14),
                ),
                clipBehavior: Clip.antiAlias,
                child: attachment.isImage && attachment.path != null
                    ? Image.file(File(attachment.path!),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const Icon(CupertinoIcons.photo, color: muted))
                    : Padding(
                        padding: const EdgeInsets.all(8),
                        child: Row(children: [
                          const Icon(CupertinoIcons.doc_text,
                              size: 18, color: blue),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(attachment.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 11, color: ink)),
                          ),
                        ]),
                      ),
              ),
              Positioned(
                right: -5,
                top: -5,
                child: GestureDetector(
                  onTap: () => onRemove(index),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(
                        color: ink, shape: BoxShape.circle),
                    child: const Icon(CupertinoIcons.xmark,
                        size: 11, color: Colors.white),
                  ),
                ),
              ),
            ]);
          },
        ),
      );
}

/// Model content for [text] plus [attachments]: plain text when there are
/// no attachments, otherwise multimodal parts — text files inlined with
/// their file name, images as base64 image_url parts read from disk.
/// Shared by chat turns and task dispatch (including retries).
Object attachmentContentParts(String text, List<ChatAttachment> attachments) {
  if (attachments.isEmpty) return text;
  final textParts = <String>[
    if (text.trim().isNotEmpty) text,
    for (final attachment in attachments)
      if (!attachment.isImage)
        '【附件文件：${attachment.name}】\n${attachment.textContent ?? ''}',
  ];
  final parts = <Map<String, Object?>>[
    {
      'type': 'text',
      'text': textParts.isEmpty ? '请看附件。' : textParts.join('\n\n'),
    },
  ];
  for (final attachment in attachments.where((a) => a.isImage)) {
    final path = attachment.path;
    if (path == null) continue;
    try {
      final bytes = File(path).readAsBytesSync();
      parts.add({
        'type': 'image_url',
        'image_url': {
          'url': 'data:${attachment.mime};base64,${base64Encode(bytes)}',
        },
      });
    } catch (_) {
      parts.add({
        'type': 'text',
        'text': '【图片附件 ${attachment.name} 已丢失，无法读取】',
      });
    }
  }
  return parts;
}

/// Image thumbnails and file cards, used in chat bubbles, task cards and
/// the archive.
class AttachmentViews extends StatelessWidget {
  const AttachmentViews({super.key, required this.attachments});
  final List<ChatAttachment> attachments;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: attachments.map((attachment) {
          if (attachment.isImage && attachment.path != null) {
            return ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.file(
                File(attachment.path!),
                width: 120,
                height: 120,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  width: 120,
                  height: 80,
                  color: const Color(0xFFF1F3F6),
                  alignment: Alignment.center,
                  child: const Text('图片已丢失',
                      style: TextStyle(fontSize: 11, color: muted)),
                ),
              ),
            );
          }
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F3F6),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(CupertinoIcons.doc_text, size: 18, color: blue),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(attachment.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: ink)),
              ),
            ]),
          );
        }).toList(),
      );
}
