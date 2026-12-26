import { configureBrand } from './brand.mjs';
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { resolve, dirname } from 'node:path';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
function update(path, transform) {
  const target = resolve(root, path);
  if (!existsSync(target)) throw new Error(`Generate platform scaffolding first: missing ${path}`);
  writeFileSync(target, transform(readFileSync(target, 'utf8')));
}

update('android/app/src/main/AndroidManifest.xml', source => {
  if (!source.includes('android.permission.INTERNET')) {
    source = source.replace(/(<manifest[^>]*>)/, '$1\n    <uses-permission android:name="android.permission.INTERNET" />');
  }
  if (!source.includes('android.permission.ACCESS_NETWORK_STATE')) {
    source = source.replace('<application', '<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />\n    <application');
  }
  if (!source.includes('android.permission.BLUETOOTH_CONNECT')) {
    source = source.replace('<application', '<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />\n    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />\n    <application');
  }
  source = source.replace(/android:label="[^"]*"/, 'android:label="MKPOS Plus"');
  for (const [key, value] of [['allowBackup', 'false'], ['usesCleartextTraffic', 'false']]) {
    const attribute = new RegExp(`android:${key}="[^"]*"`);
    source = attribute.test(source) ? source.replace(attribute, `android:${key}="${value}"`)
      : source.replace('<application', `<application\n        android:${key}="${value}"`);
  }
  return source;
});

update('ios/Runner/Info.plist', source => {
  source = source.replace(/(<key>CFBundle(?:Display)?Name<\/key>\s*<string>)[^<]*(<\/string>)/g, '$1MKPOS Plus$2');
  // Privacy keys must belong to the root dictionary, outside scene settings.
  source = source.replace(/[ \t]*<key>NSCameraUsageDescription<\/key>\s*<string>[^<]*<\/string>\r?\n/g, '');
  source = source.replace(/(\r?\n)(<\/dict>\s*<\/plist>\s*)$/, '$1\t<key>NSCameraUsageDescription</key>$1\t<string>Scan barcodes and take product photos for your inventory.</string>$1$2');
  source = source.replace(/[ \t]*<key>NSPhotoLibraryUsageDescription<\/key>\s*<string>[^<]*<\/string>\r?\n/g, '');
  source = source.replace(/(\r?\n)(<\/dict>\s*<\/plist>\s*)$/, '$1\t<key>NSPhotoLibraryUsageDescription</key>$1\t<string>Choose product photos for your inventory.</string>$1$2');
  return source;
});

// Enable the secure-storage plugin's Keychain capability for every build config.
writeFileSync(resolve(root, 'ios/Runner/Runner.entitlements'), `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>keychain-access-groups</key><array/></dict></plist>
`);
update('ios/Runner.xcodeproj/project.pbxproj', source => source
  .replace(/^[ \t]*CODE_SIGN_ENTITLEMENTS = Runner\/Runner.entitlements;\r?\n/gm, '')
  .replace(
  /^([ \t]*)(PRODUCT_BUNDLE_IDENTIFIER = [^;]+;)(\r?\n)/gm,
  (line, indent, setting, newline) => line.includes('RunnerTests') ? line
    : `${indent}${setting}${newline}${indent}CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;${newline}`,
));
configureBrand(root);
console.log('Configured native policies, Keychain, camera permission and MKPOS launch screens.');
