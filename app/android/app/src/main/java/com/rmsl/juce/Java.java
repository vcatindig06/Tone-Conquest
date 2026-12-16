package com.rmsl.juce;

import android.content.Context;

/**
 * The startup hook JUCE looks for on Android.
 *
 * JUCE needs the app Context before it can use any Android class. It caches
 * those classes in native code, and it fills the cache only through this
 * method. libtoneconquest.so registers the method when it loads, so this call
 * must come after the library is loaded and before the first JUCE call.
 *
 * The static block loads the library first. The name and the signature must
 * stay exactly as they are: JUCE finds this class by name and registers the
 * native method itself.
 */
public class Java {
    static {
        System.loadLibrary("toneconquest");
    }

    public static native void initialiseJUCE(Context context);
}
