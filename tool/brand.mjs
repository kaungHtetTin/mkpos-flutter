// Regenerate the native vector resources and the synchronous first-frame
// painter from the same two paths. Raster fallbacks use that painter too.
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { execFileSync } from "node:child_process";

export function configureBrand(root) {
  const read = (file) => readFileSync(resolve(root, file), "utf8");
  function write(file, source) {
    const path = resolve(root, file);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, source);
  }
  const svg = read("assets/branding/mkpos-mark.svg");
  const [letter, smile] = [...svg.matchAll(/<path .*? d="([^"]+)"/g)].map(
    (m) => m[1],
  );
  const [start, end] = [...svg.matchAll(/stop-color="#(\w+)"/g)].map(
    (m) => m[1],
  );
  const [, x1, y1, x2, y2] = svg.match(
    /x1="(\d+)" y1="(\d+)" x2="(\d+)" y2="(\d+)"/,
  );
  function dartPath(data) {
    const methods = {
      M: "moveTo",
      L: "lineTo",
      Q: "quadraticBezierTo",
      C: "cubicTo",
      Z: "close",
    };
    return data
      .split(/ (?=[A-Za-z])/)
      .map((command) => {
        const [op, ...args] = command.split(" ");
        if (!methods[op] || args.some((n) => !Number.isFinite(Number(n))))
          throw Error("Unsupported path command " + command);
        return ".." + methods[op] + "(" + args.join(", ") + ")";
      })
      .join("\n");
  }
  const painter = "lib/core/ui/mkpos_mark.g.dart";
  write(
    painter,
    `// Generated from assets/branding/mkpos-mark.svg by tool/configure-platforms.mjs.
import 'dart:ui' as ui;

abstract final class MkposMark {
  static const size = 128.0;
  static final _letter = ui.Path()${dartPath(letter)};
  static final _smile = ui.Path()${dartPath(smile)};
  static final _ink = ui.Paint()..shader = ui.Gradient.linear(
    const ui.Offset(${x1},${y1}),const ui.Offset(${x2},${y2}),
    const [ui.Color(0xff${start}),ui.Color(0xff${end})],
  );
  static void paint(ui.Canvas canvas, {double smileLift = 0}) {
    canvas.drawPath(_letter,_ink);
    canvas.save();
    canvas.translate(0,size);
    canvas.scale(1,1+smileLift);
    canvas.translate(0,-size);
    canvas.drawPath(_smile,_ink);
    canvas.restore();
  }
}
`,
  );
  execFileSync(
    process.platform === "win32" ? "dart.bat" : "dart",
    ["format", painter],
    { cwd: root, shell: process.platform === "win32" },
  );

  const res = "android/app/src/main/res/";
  const xml = '<?xml version="1.0" encoding="utf-8"?>\n';
  const ns = 'xmlns:android="http://schemas.android.com/apk/res/android"';
  function resource(file, source) {
    write(res + file + ".xml", xml + source + "\n");
  }
  const gradient = `<aapt:attr name="android:fillColor">
                <gradient android:startX="${x1}" android:startY="${y1}" android:endX="${x2}" android:endY="${y2}"
                    android:startColor="#${start}" android:endColor="#${end}" />
            </aapt:attr>`;
  function vector(file, dp, viewport, mono = false) {
    const inset = (viewport - 128) / 2;
    const fill = mono ? 'android:fillColor="#FFFFFF"' : "";
    const ink = mono ? "" : gradient;
    resource(
      "drawable/" + file,
      `<vector ${ns} xmlns:aapt="http://schemas.android.com/aapt"
    android:width="${dp}dp" android:height="${dp}dp"
    android:viewportWidth="${viewport}" android:viewportHeight="${viewport}">
    <group android:translateX="${inset}" android:translateY="${inset}">
        <path android:name="letter" ${fill} android:pathData="${letter}">
            ${ink}
        </path>
        <group android:name="smile" android:pivotX="64" android:pivotY="110">
            <path ${fill} android:pathData="${smile}">
                ${ink}
            </path>
        </group>
    </group>
</vector>`,
    );
  }
  // Keep the entire mark within the central 66dp adaptive-icon safe circle.
  vector("mkpos_foreground", 108, 300);
  vector("mkpos_monochrome", 108, 300, true);
  for (const api of [26, 33]) {
    resource(
      "mipmap-anydpi-v" + api + "/ic_launcher",
      `<adaptive-icon ${ns}>
    <background android:drawable="@android:color/white" />
    <foreground android:drawable="@drawable/mkpos_foreground" />${api === 33 ? '\n    <monochrome android:drawable="@drawable/mkpos_monochrome" />' : ""}
</adaptive-icon>`,
    );
  }
  vector("mkpos_mark", 128, 128);
  // Android 12+ uses a 288dp canvas for icons without a background plate.
  vector("mkpos_launch", 288, 288);
  resource(
    "drawable/mkpos_animated",
    `<animated-vector ${ns} android:drawable="@drawable/mkpos_launch">
    <target android:name="smile" android:animation="@animator/mkpos_smile" />
</animated-vector>`,
  );
  resource(
    "animator/mkpos_smile",
    `<set ${ns} android:ordering="together">
    <objectAnimator android:propertyName="scaleX" android:valueFrom="0.58" android:valueTo="1"
        android:valueType="floatType" android:duration="460" android:interpolator="@android:interpolator/fast_out_slow_in" />
    <objectAnimator android:propertyName="scaleY" android:valueFrom="0.28" android:valueTo="1"
        android:valueType="floatType" android:duration="460" android:interpolator="@android:interpolator/fast_out_slow_in" />
</set>`,
  );
  for (const dir of ["drawable", "drawable-v21"]) {
    resource(
      dir + "/launch_background",
      `<layer-list ${ns}>
    <item android:drawable="@color/mkpos_launch_background" />
    <item android:gravity="center" android:drawable="@drawable/mkpos_mark" />
</layer-list>`,
    );
  }
  for (const [dir, color] of [
    ["values", "#FFFFFF"],
    ["values-night", "#101820"],
  ]) {
    resource(
      dir + "/mkpos_launch_colors",
      `<resources>
    <color name="mkpos_launch_background">${color}</color>
</resources>`,
    );
    const styles = read(res + dir + "/styles.xml");
    write(
      res + dir + "-v31/styles.xml",
      styles.replace(
        /(<style name="LaunchTheme"[^>]*>)/,
        `$1
        <item name="android:windowSplashScreenBackground">@color/mkpos_launch_background</item>
        <item name="android:windowSplashScreenAnimatedIcon">@drawable/mkpos_animated</item>
        <item name="android:windowSplashScreenAnimationDuration">460</item>`,
      ),
    );
  }
  const storyboard = "ios/Runner/Base.lproj/LaunchScreen.storyboard";
  write(
    storyboard,
    read(storyboard)
      .replace(
        'contentMode="center" image="LaunchImage"',
        'contentMode="scaleAspectFit" image="LaunchImage"',
      )
      .replace(
        /\s*<constraints>\s*<constraint firstAttribute="width" constant="\d+" id="mkpos-splash-width"\/>\s*<constraint firstAttribute="height" constant="\d+" id="mkpos-splash-height"\/>\s*<\/constraints>/g,
        "",
      )
      .replace(
        /(image="LaunchImage"[^>]*>)/,
        `$1
                                <constraints>
                                    <constraint firstAttribute="width" constant="128" id="mkpos-splash-width"/>
                                    <constraint firstAttribute="height" constant="128" id="mkpos-splash-height"/>
                                </constraints>`,
      )
      .replace(
        /<image name="LaunchImage" width="\d+" height="\d+"\/>/,
        '<image name="LaunchImage" width="128" height="128"/>',
      )
      .replace(
        /<color key="backgroundColor" [^>]*\/>/,
        '<color key="backgroundColor" name="LaunchBackground"/>',
      )
      .replace(
        /(\s*<namedColor name="LaunchBackground">[\s\S]*?<\/namedColor>)?\s*<\/resources>/,
        `
        <namedColor name="LaunchBackground">
            <color red="1" green="1" blue="1" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>
        </namedColor>
    </resources>`,
      ),
  );
  const component = (red, green, blue) => ({
    "color-space": "srgb",
    components: { alpha: "1.000", red, green, blue },
  });
  write(
    "ios/Runner/Assets.xcassets/LaunchBackground.colorset/Contents.json",
    JSON.stringify(
      {
        colors: [
          { idiom: "universal", color: component("1.000", "1.000", "1.000") },
          {
            idiom: "universal",
            appearances: [{ appearance: "luminosity", value: "dark" }],
            color: component("0x10", "0x18", "0x20"),
          },
        ],
        info: { author: "xcode", version: 1 },
      },
      null,
      2,
    ) + "\n",
  );
}
