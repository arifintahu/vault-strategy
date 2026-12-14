/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_CHAIN_ID?: string;
  readonly VITE_CHAIN_NAME?: string;
  readonly VITE_RPC_URL?: string;
  readonly VITE_BLOCK_EXPLORER_URL?: string;
  readonly VITE_VAULT_BTC_ADDRESS?: string;
  readonly VITE_MOCK_AAVE_ADDRESS?: string;
  readonly VITE_ORACLE_EMA_ADDRESS?: string;
  readonly VITE_STRATEGY_FACTORY_ADDRESS?: string;
  readonly VITE_WALLETCONNECT_PROJECT_ID?: string;
}
