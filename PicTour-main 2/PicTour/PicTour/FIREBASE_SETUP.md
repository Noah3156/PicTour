# Firebase Setup Instructions

## Step 1: Create Firebase Project

1. Go to [Firebase Console](https://console.firebase.google.com/)
2. Click "Add project" → name it (e.g., "pictour-prod")
3. Follow the setup wizard (you can disable Google Analytics for now if you want)

## Step 2: Add iOS App to Firebase

1. In your Firebase project, click the iOS icon "Add app"
2. Fill in:
   - **iOS bundle ID**: `NoahSegura.PicTour` (must match your Xcode project's bundle identifier)
   - **App nickname**: Pictour iOS (optional)
   - Skip App Store ID for now
3. Click "Register app"
4. **Download `GoogleService-Info.plist`** when it appears
5. **Drag `GoogleService-Info.plist` into your Xcode project**:
   - Open Xcode
   - Drag the file into the `PicTour` folder in your project navigator
   - Make sure "Copy items if needed" is checked
   - Make sure your app target is selected

## Step 3: Add Firebase SDK via Swift Package Manager

1. In Xcode: **File → Add Packages...**
2. Paste this URL: `https://github.com/firebase/firebase-ios-sdk`
3. Click "Add Package"
4. Select these products (you can add more later if needed):
   - ✅ **FirebaseAuth**
   - ✅ **FirebaseFirestore**
   - ✅ **FirebaseStorage**
   - ✅ **FirebaseFirestoreSwift** (for Codable support)
5. Click "Add Package"

## Step 4: Enable Firebase Services

### Enable Authentication
1. In Firebase Console: **Build → Authentication → Get started**
2. Go to **Sign-in method** tab
3. Enable **Email/Password**
4. Click "Save"

### Enable Firestore Database
1. In Firebase Console: **Build → Firestore Database → Create database**
2. Start in **test mode** (for development)
3. Choose a location (pick one close to you)
4. Click "Enable"

### Enable Storage
1. In Firebase Console: **Build → Storage → Get started**
2. Start in **test mode** (for development)
3. Click "Enable"

## Step 5: Firestore Security Rules (for test mode)

For development, you can use these basic rules. **Later, you should tighten them for production:**

**Firestore Rules:**
```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /spots/{document=**} {
      allow read, write: if request.auth != null;
    }
    match /users/{document=**} {
      allow read: if true;
      allow write: if request.auth != null && request.auth.uid == resource.data.userId;
    }
  }
}
```

**Storage Rules:**
```
rules_version = '2';
service firebase.storage {
  match /b/{bucket}/o {
    match /spots/{allPaths=**} {
      allow read: if true;
      allow write: if request.auth != null;
    }
  }
}
```

## Step 6: Build and Run

1. Open your project in Xcode
2. Make sure `GoogleService-Info.plist` is in your project
3. Build the project (⌘B)
4. Run the app (⌘R)

The app should now:
- Show a login screen if not authenticated
- Allow you to sign up/login
- Show the spot feed after login
- Allow you to add new spots with photos

## Troubleshooting

- **"FirebaseApp.configure() failed"**: Make sure `GoogleService-Info.plist` is in your project and added to the target
- **"Permission denied"**: Check your Firestore/Storage security rules
- **"No such module 'FirebaseX'"**: Make sure you added the Firebase packages via SPM and they're linked to your target

