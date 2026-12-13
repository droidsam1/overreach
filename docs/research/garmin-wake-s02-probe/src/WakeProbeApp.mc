import Toybox.Application;
import Toybox.Attention;
import Toybox.Background;
import Toybox.Notifications;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;

(:background)
class WakeProbeApp extends Application.AppBase {
    function initialize() {
        AppBase.initialize();
    }

    function onStart(state) {
        Background.registerForTemporalEvent(new Time.Duration(5 * 60));
    }

    function getServiceDelegate() {
        return [new WakeProbeService()];
    }
}

(:background)
class WakeProbeService extends System.ServiceDelegate {
    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() {
        var heartRate = SensorHistory.getHeartRateHistory({:period => 1});
        var stress = SensorHistory.getStressHistory({:period => 1});
        var battery = SensorHistory.getBodyBatteryHistory({:period => 1});
        System.println("temporal callback; samples present=" +
            (heartRate != null && stress != null && battery != null).toString());
        Notifications.showNotification("Wake probe", "Background notification", null);
        Attention.vibrate([new Attention.VibeProfile(50, 1000)]);
        Attention.playTone(Attention.TONE_ALERT_HI);
        Background.exit(null);
    }
}
