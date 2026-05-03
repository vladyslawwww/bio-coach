import { create } from 'zustand';

interface AppState {
  isOfflineMode: boolean;
  setOfflineMode: (status: boolean) => void;
}

export const useAppStore = create<AppState>((set) => ({
  isOfflineMode: false,
  setOfflineMode: (status) => set({ isOfflineMode: status }),
}));