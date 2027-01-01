using System;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows.Forms;
using Windows.Devices.Geolocation;
using Windows.Foundation;
using Windows.Security.Authorization.AppCapabilityAccess;

internal static class WindowsLocation
{
    [STAThread]
    private static int Main(string[] args)
    {
        if (args.Length != 3 || (args[0] != "Foreground" && args[0] != "Scheduled") ||
            (args[2] != "Coordinates" && args[2] != "Diagnostics"))
            return 2;

        bool includeCoordinates = args[2] == "Coordinates";
        if (args[0] == "Scheduled")
            return RunAsync(false, args[1], includeCoordinates).GetAwaiter().GetResult();

        Application.EnableVisualStyles();
        int result = 2;
        using (var window = new Form { Text = "WinBox automatic location", ClientSize = new System.Drawing.Size(430, 120), StartPosition = FormStartPosition.CenterScreen })
        using (var button = new Button { Text = "Request Windows location", Dock = DockStyle.Fill })
        {
            window.Controls.Add(button);
            button.Click += async (sender, e) =>
            {
                button.Enabled = false;
                result = await RunAsync(true, args[1], includeCoordinates);
                window.Close();
            };
            Application.Run(window);
        }
        return result;
    }

    private static async Task<int> RunAsync(bool foreground, string outputPath, bool includeCoordinates)
    {
        string mode = foreground ? "Foreground" : "Scheduled";
        string status = "Error";
        string detail;
        try
        {
            if (foreground)
            {
                var permission = await WaitForOperation(Geolocator.RequestAccessAsync(), TimeSpan.FromSeconds(60));
                if (permission != GeolocationAccessStatus.Allowed)
                    return WriteResult(outputPath, mode, "PermissionDenied", permission.ToString());
            }
            else
            {
                var access = AppCapability.Create("location").CheckAccess();
                if (access != AppCapabilityAccessStatus.Allowed)
                    return WriteResult(outputPath, mode, "PermissionUnavailable", access.ToString());
            }

            var locator = new Geolocator();
            var position = await WaitForOperation(locator.GetGeopositionAsync(TimeSpan.FromMinutes(2), TimeSpan.FromSeconds(15)), TimeSpan.FromSeconds(20));
            var candidate = position.Coordinate;
            var point = candidate.Point.Position;
            if (double.IsNaN(point.Latitude) || Math.Abs(point.Latitude) > 90 ||
                double.IsNaN(point.Longitude) || Math.Abs(point.Longitude) > 180 ||
                double.IsNaN(candidate.Accuracy) || double.IsInfinity(candidate.Accuracy) || candidate.Accuracy <= 0)
                return WriteResult(outputPath, mode, "InvalidPosition", "Windows returned an invalid position.");

            status = "Located";
            detail = string.Format(CultureInfo.InvariantCulture, "Source={0}{3}AccuracyMeters={1:R}{3}FixUtc={2:o}",
                candidate.PositionSource, candidate.Accuracy, candidate.Timestamp.UtcDateTime, Environment.NewLine);
            if (includeCoordinates)
                detail += string.Format(CultureInfo.InvariantCulture, "{2}Latitude={0:R}{2}Longitude={1:R}",
                    point.Latitude, point.Longitude, Environment.NewLine);
        }
        catch (TimeoutException)
        {
            detail = "The location request timed out.";
        }
        catch (Exception ex)
        {
            detail = string.Format(CultureInfo.InvariantCulture, "{0} (0x{1:X8})",
                ex.GetType().Name, Marshal.GetHRForException(ex));
        }
        return WriteResult(outputPath, mode, status, detail);
    }

    private static async Task<T> WaitForOperation<T>(IAsyncOperation<T> operation, TimeSpan timeout)
    {
        try
        {
            var timer = System.Diagnostics.Stopwatch.StartNew();
            while (operation.Status == AsyncStatus.Started && timer.Elapsed < timeout)
                await Task.Delay(100);

            if (operation.Status == AsyncStatus.Started)
            {
                operation.Cancel();
                throw new TimeoutException();
            }
            return operation.GetResults();
        }
        finally
        {
            if (operation.Status != AsyncStatus.Started)
                operation.Close();
        }
    }

    private static int WriteResult(string path, string mode, string status, string detail)
    {
        File.WriteAllLines(path, new[] { "Mode=" + mode, "Status=" + status, detail });
        return status == "Located" ? 0 : 1;
    }
}
