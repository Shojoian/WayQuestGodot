package org.wayfinder.sensors;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.pm.PackageManager;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.location.Location;
import android.location.LocationListener;
import android.location.LocationManager;
import android.os.Build;
import android.os.Bundle;
import android.os.Looper;
import android.os.SystemClock;
import android.view.Surface;
import android.view.WindowManager;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;

/**
 * WayFinder sensor bridge: reports the phone's compass heading to GDScript.
 *
 * Godot exposes no magnetometer, so this tiny library plugin is what makes the
 * compass say "facing". It reads the rotation vector (a fused accelerometer +
 * magnetometer + gyroscope signal), remaps it for the current display rotation
 * and publishes the azimuth of the top of the screen.
 *
 * GDScript side (scripts/device_heading.gd):
 *   Engine.has_singleton("WayFinderSensors") -> getHeading()
 *
 * The heading is written from the sensor callback and read from the Godot
 * thread, so it is a single volatile float and needs no locking.
 *
 * It also reports the phone's own position fix (Godot has no GPS API either):
 *   startLocation() -> getLatitude() / getLongitude() / getAccuracy() / getFixAgeMs()
 * The location permission is asked for on first open (requestLocationPermission()
 * from Scripts/splash_screen.gd), and again by GDScript (OS.request_permissions());
 * startLocation() returns false until it is granted. The best fix is swapped in
 * as one immutable Location, so the Godot thread reads it without locking.
 */
public class WayFinderSensors extends GodotPlugin implements SensorEventListener {

    private static final String PLUGIN_NAME = "WayFinderSensors";
    private static final long LOCATION_INTERVAL_MS = 1000L;
    private static final int LOCATION_REQUEST_CODE = 4711;
    /** A network fix may replace a GPS one only once the GPS one is this stale. */
    private static final long STALE_FIX_MS = 10000L;

    private final float[] rotationMatrix = new float[9];
    private final float[] remappedMatrix = new float[9];
    private final float[] orientation = new float[3];

    private volatile float heading = -1f;
    /** SensorManager.SENSOR_STATUS_* of the heading sensor, or -1 before any report. */
    private volatile int headingAccuracy = -1;
    private SensorManager sensorManager;
    private Sensor rotationVector;

    private volatile Location bestFix;
    private LocationManager locationManager;
    private boolean locationRunning;
    private final LocationListener locationListener = new LocationListener() {
        @Override
        public void onLocationChanged(Location location) {
            offerFix(location);
        }

        // Pre-API-30 phones call these and crash on the missing default methods.
        @Override
        public void onStatusChanged(String provider, int status, Bundle extras) {
        }

        @Override
        public void onProviderEnabled(String provider) {
        }

        @Override
        public void onProviderDisabled(String provider) {
        }
    };

    public WayFinderSensors(Godot godot) {
        super(godot);
    }

    @Override
    public String getPluginName() {
        return PLUGIN_NAME;
    }

    /** Starts the sensor. Safe to call twice. */
    @UsedByGodot
    public void startSensors() {
        if (sensorManager == null) {
            Context context = getActivity();
            if (context == null) {
                return;
            }
            sensorManager = (SensorManager) context.getSystemService(Context.SENSOR_SERVICE);
            if (sensorManager == null) {
                return;
            }
            rotationVector = sensorManager.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR);
            if (rotationVector == null) {
                rotationVector = sensorManager.getDefaultSensor(Sensor.TYPE_GEOMAGNETIC_ROTATION_VECTOR);
            }
            if (rotationVector == null) {
                rotationVector = sensorManager.getDefaultSensor(Sensor.TYPE_ORIENTATION);
            }
        }
        if (sensorManager != null && rotationVector != null) {
            sensorManager.registerListener(this, rotationVector, SensorManager.SENSOR_DELAY_UI);
        }
    }

    /** Stops the sensor (the engine calls nothing for us, so the app may too). */
    @UsedByGodot
    public void stopSensors() {
        if (sensorManager != null) {
            sensorManager.unregisterListener(this);
        }
    }

    /** Degrees clockwise from north (0 = north, 90 = east), or -1 before the first reading. */
    @UsedByGodot
    public float getHeading() {
        return heading;
    }

    /** True once a reading has arrived. */
    @UsedByGodot
    public boolean hasHeading() {
        return heading >= 0f;
    }

    /** 0 unreliable, 1 low, 2 medium, 3 high (needs a figure-8 calibration below 2); -1 unknown. */
    @UsedByGodot
    public int getHeadingAccuracy() {
        return headingAccuracy;
    }

    /** Name of the sensor in use, for the UI tooltip. */
    @UsedByGodot
    public String getSensorName() {
        return rotationVector == null ? "" : rotationVector.getName();
    }

    /** True when the app may read the position (fine or coarse permission granted). */
    @UsedByGodot
    public boolean hasLocationPermission() {
        Context context = getActivity();
        if (context == null) {
            return false;
        }
        return context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
                || context.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED;
    }

    /**
     * Shows the system "Allow location" dialog unless already granted. Returns
     * true when it is already granted. Android itself stops showing the dialog
     * after the user denies it twice.
     */
    @UsedByGodot
    public boolean requestLocationPermission() {
        if (hasLocationPermission()) {
            return true;
        }
        final Activity activity = getActivity();
        if (activity == null) {
            return false;
        }
        // Android 12+ needs both so the dialog offers Precise / Approximate.
        activity.runOnUiThread(new Runnable() {
            @Override
            public void run() {
                activity.requestPermissions(new String[] {
                    Manifest.permission.ACCESS_FINE_LOCATION,
                    Manifest.permission.ACCESS_COARSE_LOCATION,
                }, LOCATION_REQUEST_CODE);
            }
        });
        return false;
    }

    /** True when the phone's Location setting has GPS or network positioning on. */
    @UsedByGodot
    public boolean isLocationEnabled() {
        LocationManager lm = locationManager();
        if (lm == null) {
            return false;
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                return lm.isLocationEnabled();
            }
            return lm.isProviderEnabled(LocationManager.GPS_PROVIDER)
                    || lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER);
        } catch (Exception e) {
            return false;
        }
    }

    /**
     * Starts GPS + network position updates. Returns false without the location
     * permission; call again once it is granted. Safe to call twice.
     */
    @UsedByGodot
    public boolean startLocation() {
        final Activity activity = getActivity();
        final LocationManager lm = locationManager();
        if (activity == null || lm == null || !hasLocationPermission()) {
            return false;
        }
        if (locationRunning) {
            return true;
        }
        locationRunning = true;
        // requestLocationUpdates needs a Looper thread; the UI thread has one.
        activity.runOnUiThread(new Runnable() {
            @Override
            public void run() {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    requestProvider(lm, LocationManager.FUSED_PROVIDER);
                }
                requestProvider(lm, LocationManager.GPS_PROVIDER);
                requestProvider(lm, LocationManager.NETWORK_PROVIDER);
            }
        });
        return true;
    }

    @UsedByGodot
    public void stopLocation() {
        if (locationManager != null && locationRunning) {
            locationManager.removeUpdates(locationListener);
        }
        locationRunning = false;
    }

    /** True once any position fix has arrived. */
    @UsedByGodot
    public boolean hasLocation() {
        return bestFix != null;
    }

    @UsedByGodot
    public double getLatitude() {
        Location fix = bestFix;
        return fix == null ? 0.0 : fix.getLatitude();
    }

    @UsedByGodot
    public double getLongitude() {
        Location fix = bestFix;
        return fix == null ? 0.0 : fix.getLongitude();
    }

    /** Horizontal accuracy radius in metres (68% confidence), or -1 when unknown. */
    @UsedByGodot
    public float getAccuracy() {
        Location fix = bestFix;
        return fix == null || !fix.hasAccuracy() ? -1f : fix.getAccuracy();
    }

    /** Milliseconds since the current fix was taken, or -1 with no fix. */
    @UsedByGodot
    public long getFixAgeMs() {
        Location fix = bestFix;
        if (fix == null) {
            return -1L;
        }
        return (SystemClock.elapsedRealtimeNanos() - fix.getElapsedRealtimeNanos()) / 1000000L;
    }

    /** "gps" or "network", for the UI tooltip. */
    @UsedByGodot
    public String getLocationProvider() {
        Location fix = bestFix;
        return fix == null || fix.getProvider() == null ? "" : fix.getProvider();
    }

    private LocationManager locationManager() {
        if (locationManager == null) {
            Context context = getActivity();
            if (context != null) {
                locationManager = (LocationManager) context.getSystemService(Context.LOCATION_SERVICE);
            }
        }
        return locationManager;
    }

    private void requestProvider(LocationManager lm, String provider) {
        try {
            if (!lm.getAllProviders().contains(provider)) {
                return;
            }
            offerFix(lm.getLastKnownLocation(provider));
            lm.requestLocationUpdates(provider, LOCATION_INTERVAL_MS, 0f, locationListener, Looper.getMainLooper());
        } catch (SecurityException e) {
            locationRunning = false;
        } catch (Exception ignored) {
            // provider missing on this phone; the other one may still work
        }
    }

    /** Keeps the better of the current and the new fix. */
    private void offerFix(Location fix) {
        if (fix == null) {
            return;
        }
        Location old = bestFix;
        if (old == null) {
            bestFix = fix;
            return;
        }
        long newerMs = (fix.getElapsedRealtimeNanos() - old.getElapsedRealtimeNanos()) / 1000000L;
        if (newerMs < 0) {
            return;
        }
        boolean moreAccurate = fix.hasAccuracy() && (!old.hasAccuracy() || fix.getAccuracy() <= old.getAccuracy());
        boolean sameProvider = fix.getProvider() != null && fix.getProvider().equals(old.getProvider());
        if (moreAccurate || sameProvider || newerMs > STALE_FIX_MS) {
            bestFix = fix;
        }
    }

    @Override
    public void onSensorChanged(SensorEvent event) {
        if (event.values.length >= 3) {
            SensorManager.getRotationMatrixFromVector(rotationMatrix, event.values);
            remapForDisplay(rotationMatrix, remappedMatrix);
            SensorManager.getOrientation(remappedMatrix, orientation);
            float deg = (float) Math.toDegrees(orientation[0]);
            heading = ((deg % 360f) + 360f) % 360f;
        } else if (event.values.length >= 1) {
            // TYPE_ORIENTATION reports azimuth directly
            heading = ((event.values[0] % 360f) + 360f) % 360f;
        }
    }

    @Override
    public void onAccuracyChanged(Sensor sensor, int accuracy) {
        headingAccuracy = accuracy;
    }

    /** Rotate the frame so "up the screen" is what the reading describes. */
    private void remapForDisplay(float[] in, float[] out) {
        int rotation = Surface.ROTATION_0;
        try {
            WindowManager wm = (WindowManager) getActivity().getSystemService(Context.WINDOW_SERVICE);
            if (wm != null && wm.getDefaultDisplay() != null) {
                rotation = wm.getDefaultDisplay().getRotation();
            }
        } catch (Exception ignored) {
            // keep ROTATION_0
        }
        int axisX = SensorManager.AXIS_X;
        int axisY = SensorManager.AXIS_Y;
        switch (rotation) {
            case Surface.ROTATION_90:
                axisX = SensorManager.AXIS_Y;
                axisY = SensorManager.AXIS_MINUS_X;
                break;
            case Surface.ROTATION_180:
                axisX = SensorManager.AXIS_MINUS_X;
                axisY = SensorManager.AXIS_MINUS_Y;
                break;
            case Surface.ROTATION_270:
                axisX = SensorManager.AXIS_MINUS_Y;
                axisY = SensorManager.AXIS_X;
                break;
            default:
                break;
        }
        SensorManager.remapCoordinateSystem(in, axisX, axisY, out);
    }
}
