# fcmtest

A Flutter Android app and a small Node.js API for testing Firebase Cloud
Messaging (FCM) without Cloud Functions. The API runs on Render and uses FCM
HTTP v1 through the Firebase Admin SDK.

## Run the Android app

The app is registered in Firebase as `com.fcmtest.com`. The
`android/app/google-services.json` file must contain that Android client.
Install dependencies and run the app on an Android device:

```powershell
flutter pub get
flutter run
```

On launch, the app requests notification permission, registers for FCM, and
shows the Firebase Installation ID (FID). Use **Copy FID** to copy it.
Foreground messages are shown in the app; notification messages received in
the background are handled by Android.

## Deploy the API to Render

1. In Firebase Console, create or select a project and enable the Firebase Cloud
   Messaging API. Create a service-account key for a trusted server and keep the
   downloaded JSON private.
2. Push this project to a Git repository and create a **Web Service** on Render
   connected to that repository.
3. Set the service's **Root Directory** to `server`, **Build Command** to
   `npm install`, and **Start Command** to `npm start`.
4. Add these environment variables in Render's service settings:
   - `FIREBASE_SERVICE_ACCOUNT_JSON`: the full contents of the service-account
     JSON file.
   - `ADMIN_API_KEY`: a long, random secret generated for this API.
5. Deploy. Render's health check path can be set to `/health`. The service URL
   should return `{"status":"ok"}` at that path.

Never put the service-account JSON or `ADMIN_API_KEY` in Flutter, a public
repository, or client-side code. The `/send` endpoint is protected by that key;
call it only from a trusted tool or server. A key embedded in a mobile app can
be extracted and is not suitable for a production user-facing send flow.

## Send a test notification

Use the device's current FCM installation ID shown in the app as `fid` below.

In PowerShell, set the deployed Render URL, the API key, and the device token,
then send:

```powershell
$apiUrl = "https://fcmtest-hc38.onrender.com"
$apiKey = "YOUR_ADMIN_API_KEY"
$fid = "YOUR_FCM_INSTALLATION_ID"

$headers = @{ "x-api-key" = $apiKey }
$message = @{
  fid = $fid
  title = "FCM test"
  body = "Hello from your Render API"
} | ConvertTo-Json

Invoke-RestMethod -Method Post -Uri "$apiUrl/send" -Headers $headers `
  -ContentType "application/json" -Body $message
```

The response contains the FCM message ID when Firebase accepts the message.
Foreground messages appear in the app. In the background, Android displays the
notification.
