import "package:file/file.dart";
import "package:file/memory.dart";
import "package:package_config/package_config.dart";
import "package:test/test.dart";
import "package:usage_rules/core/dependencies_locator.dart";

void main() {
  const projectRoot = "/some_root";

  DependenciesLocator buildDepsLocator(PackageConfigLoader loader) {
    final fs = MemoryFileSystem();
    return DependenciesLocator(
      packageRootPath: projectRoot,
      fileSystem: fs,
      findPackageConfig: loader,
    );
  }

  Package buildPackage(String name) {
    return Package(
      name,
      Uri.parse("file:///users/home/.pub-cache/$name/"),
      packageUriRoot: Uri.parse("lib/"),
    );
  }

  void writePubspecOnFileSystem(FileSystem fs, String content) {
    final dir = fs.directory(projectRoot);
    dir.createSync(recursive: true);
    final pubspecFile = fs.file("$projectRoot/pubspec.yaml");
    pubspecFile.writeAsStringSync(content);
  }

  group("PackagesLocator", () {
    group(".allDirectDependencies", () {
      test("finds our direct dependencies' dirs", () async {
        final locator = buildDepsLocator(
          (dir) async => PackageConfig([
            buildPackage("foo"),
            buildPackage("bar"),
            buildPackage("baz"),
            buildPackage("transitive_package"),
          ]),
        );
        writePubspecOnFileSystem(locator.fileSystem, """
name: some_package
dependencies:
  foo: ^1.0.0
  bar: ^2.0.0
dev_dependencies:
  baz: ^3.0.0
""");
        addTearDown(() {
          locator.fileSystem.directory(projectRoot).deleteSync(recursive: true);
        });

        final uris = await locator.allDirectDependencies();

        expect(
          uris,
          containsAll([
            Uri.parse("file:///users/home/.pub-cache/foo/"),
            Uri.parse("file:///users/home/.pub-cache/bar/"),
            Uri.parse("file:///users/home/.pub-cache/baz/"),
          ]),
        );
      });
      test("throws when package config is missing", () async {
        final locator = buildDepsLocator(
          (dir) async => null,
        );
        writePubspecOnFileSystem(locator.fileSystem, """
name: some_package
dependencies:
  foo: ^1.0.0
""");
        addTearDown(() {
          locator.fileSystem.directory(projectRoot).deleteSync(recursive: true);
        });

        await expectLater(
          locator.allDirectDependencies(),
          throwsA(isA<NoPackageConfigException>()),
        );
      });
      test("throws when pubspec is missing", () async {
        final locator = buildDepsLocator(
          (dir) async => PackageConfig([
            buildPackage("foo"),
          ]),
        );

        await expectLater(
          locator.allDirectDependencies(),
          throwsA(isA<PubspecNotFoundException>()),
        );
      });
      test(
        "throws when a dep is listed but no corresponding config found",
        () async {
          final locator = buildDepsLocator(
            (dir) async => PackageConfig([
              buildPackage("bar"),
            ]),
          );
          writePubspecOnFileSystem(locator.fileSystem, """
name: some_package
dependencies:
  foo: ^1.0.0
""");
          addTearDown(() {
            locator.fileSystem
                .directory(projectRoot)
                .deleteSync(recursive: true);
          });

          await expectLater(
            locator.allDirectDependencies(),
            throwsA(isA<DependencyNotFoundException>()),
          );
        },
      );
    });
  });
}
