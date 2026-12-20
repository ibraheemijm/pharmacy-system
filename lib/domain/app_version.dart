// Version numbers for the updater (P6-04). Pure.

class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.major, this.minor, this.patch, [this.build = 0]);

  final int major;
  final int minor;
  final int patch;
  final int build;

  static final _re = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?$');

  /// Parses `1.2.3` or `1.2.3+4` (a leading `v` is accepted); null if invalid.
  static AppVersion? tryParse(String text) {
    final m = _re.firstMatch(text.trim());
    if (m == null) return null;
    return AppVersion(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      m.group(4) == null ? 0 : int.parse(m.group(4)!),
    );
  }

  @override
  int compareTo(AppVersion o) {
    for (final c in [
      major.compareTo(o.major),
      minor.compareTo(o.minor),
      patch.compareTo(o.patch),
      build.compareTo(o.build),
    ]) {
      if (c != 0) return c;
    }
    return 0;
  }

  bool isNewerThan(AppVersion o) => compareTo(o) > 0;

  @override
  String toString() => build == 0 ? '$major.$minor.$patch' : '$major.$minor.$patch+$build';

  @override
  bool operator ==(Object other) => other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch, build);
}
