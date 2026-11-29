# Run after `flutter create`. Sets the application id, permissions, cleartext, release signing and the Wi-Fi binding channel.
import os, re, shutil
root = os.path.join(os.getcwd(), 'android')
man = os.path.join(root, 'app/src/main/AndroidManifest.xml')
m = open(man).read()
perms = ''.join('<uses-permission android:name="android.permission.%s"/>\n    ' % p for p in
                ['INTERNET', 'ACCESS_NETWORK_STATE', 'ACCESS_WIFI_STATE', 'CHANGE_NETWORK_STATE'])
m = m.replace('<application', perms + '<application', 1)
m = m.replace('<application', '<application android:usesCleartextTraffic="true"', 1)
open(man, 'w').write(m)
g = os.path.join(root, 'app/build.gradle.kts')
s = open(g).read()
s = re.sub(r'applicationId\s*=\s*"[^"]*"', 'applicationId = "com.abdo.hotspotlogin"', s)
s = re.sub(r'namespace\s*=\s*"[^"]*"', 'namespace = "com.abdo.hotspotlogin"', s)
s = 'import java.util.Properties\nimport java.io.FileInputStream\n' + s
s = s.replace('android {', '''val ksProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) load(FileInputStream(f))
}
android {''', 1)
s = s.replace('buildTypes {', '''signingConfigs {
        create("release") {
            storeFile = file(ksProps.getProperty("storeFile"))
            storePassword = ksProps.getProperty("storePassword")
            keyAlias = ksProps.getProperty("keyAlias")
            keyPassword = ksProps.getProperty("keyPassword")
        }
    }
    buildTypes {''', 1)
s = s.replace('signingConfig = signingConfigs.getByName("debug")', 'signingConfig = signingConfigs.getByName("release")\n            isMinifyEnabled = true\n            isShrinkResources = true\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")')
shutil.copy('android_patch/proguard-rules.pro', os.path.join(root, 'app/proguard-rules.pro'))
open(g, 'w').write(s)
# MainActivity in the right package folder
kt_dir = os.path.join(root, 'app/src/main/kotlin')
for d, _, fs in os.walk(kt_dir):
    for f in fs:
        if f == 'MainActivity.kt':
            os.remove(os.path.join(d, f))
dest = os.path.join(kt_dir, 'com/abdo/hotspotlogin')
os.makedirs(dest, exist_ok=True)
shutil.copy('android_patch/MainActivity.kt', os.path.join(dest, 'MainActivity.kt'))

shutil.rmtree("test", ignore_errors=True)  # default widget test references MyApp
