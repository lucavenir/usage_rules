import "dart:io" as io;

import "package:file/file.dart" as file;
import "package:file/local.dart" as local;
import "package:package_config/package_config.dart" as pkg;
import "package:path/path.dart" as path;
import "package:pubspec_parse/pubspec_parse.dart";

typedef PackageConfigLoader =
    Future<pkg.PackageConfig?> Function(io.Directory directory);

class DependenciesLocator {
  const DependenciesLocator({
    required this.packageRootPath,
    this.fileSystem = const local.LocalFileSystem(),
    this.findPackageConfig = _findPackageConfig,
  });
  final String packageRootPath;
  final file.FileSystem fileSystem;
  final PackageConfigLoader findPackageConfig;

  Future<List<Uri>> allDirectDependencies() async {
    final allPubspecs = _allPubspecs();
    final dependencies = allPubspecs
        .map((e) {
          final overrides = e.dependencyOverrides.keys.toSet();
          final dependencies = e.dependencies.keys.toSet();
          final devDependencies = e.devDependencies.keys.toSet();
          return [
            overrides,
            dependencies.where((element) => !overrides.contains(element)),
            devDependencies.where((element) => !overrides.contains(element)),
          ];
        })
        .expand((element) => element)
        .expand((element) => element)
        .toSet();

    final directDependenciesRoots = await _fetchPackageConfigFromFileSystem();
    final resolved = directDependenciesRoots.packages
        .where((pkg) => dependencies.contains(pkg.name))
        .map((pkg) => pkg.root)
        .toList();

    if (resolved.length != dependencies.length) {
      final foundDependencyNames = directDependenciesRoots.packages
          .map((pkg) => pkg.name)
          .toSet();
      final missingDependencies = dependencies
          .where((dep) => !foundDependencyNames.contains(dep))
          .toList();
      throw DependencyNotFoundException(missingDependencies);
    }

    return resolved;
  }

  Future<pkg.PackageConfig> _fetchPackageConfigFromFileSystem() async {
    final rootdir = fileSystem.directory(packageRootPath);
    final config = await findPackageConfig(rootdir);
    if (config == null) {
      throw const NoPackageConfigException();
    }
    return config;
  }

  static Future<pkg.PackageConfig?> _findPackageConfig(io.Directory directory) {
    return pkg.findPackageConfig(directory);
  }

  List<Pubspec> _allPubspecs() {
    final mainPubspec = _extractPubspec(mainPubspecPath);
    final pubspecs = [mainPubspec];

    if (mainPubspec.workspace case final list?) {
      for (final relativePath in list) {
        final childPubspecPath = path.join(
          packageRootPath,
          relativePath,
          "pubspec.yaml",
        );
        final pubspec = _extractPubspec(childPubspecPath);
        pubspecs.add(pubspec);
      }
    }

    return pubspecs;
  }

  Pubspec _extractPubspec(String pubspecPath) {
    final String pubspecFile;
    try {
      pubspecFile = fileSystem.file(pubspecPath).readAsStringSync();
    } on file.FileSystemException catch (exception) {
      throw PubspecNotFoundException(
        path: pubspecPath,
        exception: exception,
      );
    }

    final pubspec = Pubspec.parse(pubspecFile);
    return pubspec;
  }

  String get mainPubspecPath {
    return path.join(packageRootPath, "pubspec.yaml");
  }
}

class DependencyNotFoundException implements Exception {
  const DependencyNotFoundException(this.missingDependencies);
  final List<String> missingDependencies;

  @override
  String toString() {
    return "Couldn't find the following dependencies in package_config: "
        "${missingDependencies.join(", ")}. "
        "Please make sure they are listed in your pubspec.yaml and run `dart pub get`.";
  }
}

class PubspecNotFoundException implements Exception {
  const PubspecNotFoundException({
    required this.path,
    required this.exception,
  });
  final String path;
  final file.FileSystemException exception;

  @override
  String toString() {
    return "Couldn't find a pubspec.yaml at path: $path. "
        "Please make sure the path is correct and the file exists. "
        "Original exception: $exception";
  }
}

class NoPackageConfigException implements Exception {
  const NoPackageConfigException();

  @override
  String toString() {
    return "package_config wasn't able to find your .dart_tool/package_config.json file. "
        "To make sure your dependencies are set up correctly, run `dart pub get`, or "
        "try running removing `./dart_tool` and running `dart pub get` again.";
  }
}
