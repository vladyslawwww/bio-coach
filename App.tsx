import './global.css';
import React from 'react';
import { Text, View } from 'react-native';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { useAppStore } from './src/store/useAppStore';

const queryClient = new QueryClient();

export default function App() {
  const isOfflineMode = useAppStore((state) => state.isOfflineMode);

  return (
    <QueryClientProvider client={queryClient}>
      <View className="flex-1 items-center justify-center bg-zinc-950">
        <Text className="text-3xl font-bold text-emerald-400">Bio-Coach Initialized</Text>
        <Text className="text-zinc-400 mt-2">
          Status: {isOfflineMode ? 'Offline Mode' : 'Online'}
        </Text>
      </View>
    </QueryClientProvider>
  );
}