# Keep accessibility service entry points
-keep class com.rayclip.app.RayClipAccessibilityService { *; }
-keep class com.rayclip.app.ClipboardSyncService { *; }
-keep class com.rayclip.app.BootReceiver { *; }

# Keep source file and line number metadata useful after Play deobfuscates
# crashes with the release mapping.txt.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
