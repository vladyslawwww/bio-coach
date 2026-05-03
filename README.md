# Bio-Coach 🧬

A high-performance bio-coaching platform built with React Native and Expo. 

## 🏗 Architecture
This project follows a modular architecture designed for performance and offline-first capabilities.

- **UI Layer:** [NativeWind](https://www.nativewind.dev/) (Tailwind CSS for Native) for rapid, consistent styling.
- **State Management:** [Zustand](https://github.com/pmndrs/zustand) for lightweight, predictable global state.
- **Data Fetching:** [TanStack Query (v5)](https://tanstack.com/query/latest) for caching and server-state synchronization.
- **Persistence:** [react-native-mmkv](https://github.com/mrousavy/react-native-mmkv) for the fastest key-value storage available in React Native.
- **Native Bridges:** [Expo Dev Client](https://docs.expo.dev/develop/development-builds/introduction/) to support Health Connect and custom native modules.

## 🛠 Engineering Decisions
- **TypeScript Strict Mode:** Enforced for type safety across health data models.
- **Local-First:** Designed to function without an active network connection using MMKV persistence.
- **Atomic Components:** UI components are separated from business logic in the `src/` directory.

## 🚀 Getting Started
1. `npm install`
2. Connect Android device via USB (Debugging enabled).
3. `adb reverse tcp:8081 tcp:8081`
4. `npx expo run:android`