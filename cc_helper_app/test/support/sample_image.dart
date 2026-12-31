import 'dart:convert';
import 'dart:typed_data';

/// 2×2 合成图。大图通过合法 JPEG 注释段填充，保留原始压缩数据。
Uint8List sampleImage(String name, {int? size}) {
  final jpg = base64Decode(
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAACAAIDASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAb/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAABQb/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oADAMBAAIRAxEAPwCUAXhh/9k=',
  );
  if (name.endsWith('.png')) {
    return base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFklEQVR42mOs1jrLwMDAxMDAwMDAAAARMAF2XA4JUQAAAABJRU5ErkJggg==',
    );
  }
  if (name.endsWith('.webp')) {
    return base64Decode(
      'UklGRjoAAABXRUJQVlA4IC4AAACQAQCdASoCAAIAAUAmJaACdLoAA5gA/vDXA/9lY/9Kx/6Vj94L/cGZ9XX+AAAA',
    );
  }
  final label = utf8.encode(name);
  final n = size == null ? label.length : size - jpg.length - 4;
  return Uint8List.fromList([
    0xff,
    0xd8,
    0xff,
    0xfe,
    (n + 2) >> 8,
    (n + 2) & 255,
    ...label,
    ...List.filled(n - label.length, 0),
    ...jpg.skip(2),
  ]);
}
