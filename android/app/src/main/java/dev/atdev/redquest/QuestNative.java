package dev.atdev.redquest;
final class QuestNative {
    static { System.loadLibrary("redquest"); }
    static native void init(String source,String save);
    static native void tick(float dt,float forward,float strafe,float dx,float dy);
    static native void online(String state,String terrain,String edits,String status);
    static native void onlineCamera(float dt);
    static native void action(String key);
    static native float[] frame();
    static native float[] mesh(int chunk);
    static native float[] topMesh(int chunk);
    static native float[] topActors();
    static native float[] dirty();
    static native float[] actors();
    static native String save();
    static native String status();
}
