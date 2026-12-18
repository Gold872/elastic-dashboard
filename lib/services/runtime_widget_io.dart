import 'dart:io';

Future<List<String>> readJsonFilesFromDirectory(String directoryPath) async {
  final directory = Directory(directoryPath);
  if (!await directory.exists()) {
    return const [];
  }

  final contents = <String>[];
  await for (final entity in directory.list(followLinks: false)) {
    if (entity is File && entity.path.toLowerCase().endsWith('.json')) {
      contents.add(await entity.readAsString());
    }
  }
  return contents;
}
