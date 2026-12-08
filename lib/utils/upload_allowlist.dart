/// Allowed attachment extensions for school uploads (no executables or scripts).
abstract final class UploadAllowlist {
  static const extensions = <String>{
    'pdf',
    'png',
    'jpg',
    'jpeg',
    'gif',
    'webp',
    'bmp',
    'heic',
    'heif',
    'tif',
    'tiff',
    'txt',
    'csv',
    'rtf',
    'doc',
    'docx',
    'ppt',
    'pptx',
    'xls',
    'xlsx',
    'odt',
    'ods',
    'mp3',
    'm4a',
    'wav',
    'aac',
    'ogg',
    'mp4',
    'mov',
    'webm',
  };

  static const blocked = <String>{
    'exe',
    'dll',
    'bat',
    'cmd',
    'com',
    'scr',
    'ps1',
    'sh',
    'bash',
    'js',
    'mjs',
    'cjs',
    'html',
    'htm',
    'svg',
    'php',
    'phtml',
    'asp',
    'aspx',
    'jsp',
    'cgi',
    'py',
    'rb',
    'pl',
    'jar',
    'apk',
    'ipa',
    'msi',
    'dmg',
    'wasm',
    'hta',
    'vbs',
    'wsf',
    'zip',
    'rar',
    '7z',
    'gz',
    'tgz',
    'tar',
  };

  static String extensionOf(String fileName) {
    final trimmed = fileName.trim().toLowerCase();
    final dot = trimmed.lastIndexOf('.');
    if (dot <= 0 || dot == trimmed.length - 1) return '';
    return trimmed.substring(dot + 1);
  }

  static bool isAllowed(String fileName) {
    final ext = extensionOf(fileName);
    if (ext.isEmpty || blocked.contains(ext)) return false;
    return extensions.contains(ext);
  }
}
