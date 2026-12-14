import { getDefaultConfig } from '@rainbow-me/rainbowkit';
import { http } from 'wagmi';
import { chain, RPC_URL } from './chain';

export const wagmiConfig = getDefaultConfig({
  appName: 'Vault Strategy',
  // WalletConnect needs a Reown project id; injected wallets (MetaMask, Rabby, OKX…) work without one.
  projectId: import.meta.env.VITE_WALLETCONNECT_PROJECT_ID || 'vault-strategy-local',
  chains: [chain],
  transports: { [chain.id]: http(RPC_URL) },
  ssr: false,
});
