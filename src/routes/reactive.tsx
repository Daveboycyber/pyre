import { createFileRoute } from "@tanstack/react-router";
import { useAccount, useReadContract, useWriteContract, useSwitchChain } from "wagmi";
import { baseSepolia } from "@/lib/web3/chain";
import {
  PYRE_CLEANER_BASE_SEPOLIA,
  PYRE_GUARD_BASE_SEPOLIA,
  pyreCleanerAbi,
} from "@/lib/web3/reactive";

export const Route = createFileRoute("/reactive")({
  component: ReactiveDemo,
});

function ReactiveDemo() {
  const { address, isConnected, chain } = useAccount();
  const { switchChain } = useSwitchChain();
  const { writeContract, isPending } = useWriteContract();

  const onBase = chain?.id === baseSepolia.id;

  const { data: policy } = useReadContract({
    address: PYRE_CLEANER_BASE_SEPOLIA,
    abi: pyreCleanerAbi,
    functionName: "policyOf",
    args: address ? [address] : undefined,
    query: { enabled: !!address && onBase },
  });

  const { data: delegated } = useReadContract({
    address: PYRE_CLEANER_BASE_SEPOLIA,
    abi: pyreCleanerAbi,
    functionName: "isDelegated",
    args: address ? [address] : undefined,
    query: { enabled: !!address && onBase },
  });

  const enabled = policy?.[0] ?? false;
  const isDelegated = delegated ?? false;

  function enable() {
    if (!onBase) {
      switchChain({ chainId: baseSepolia.id });
      return;
    }
    writeContract({
      address: PYRE_CLEANER_BASE_SEPOLIA,
      abi: pyreCleanerAbi,
      functionName: "setPolicy",
      args: [true, true, true],
      chainId: baseSepolia.id,
    });
  }

  return (
    <div className="min-h-screen bg-black text-white p-6 max-w-xl mx-auto">
      <h1 className="text-3xl font-serif mb-2">Pyre Reactive</h1>
      <p className="text-sm text-neutral-400 mb-6">
        Autonomous spam / approval cleaner on Base Sepolia (demo).
      </p>

      {!isConnected && (
        <p className="text-amber-400">Connect a wallet to continue.</p>
      )}

      {isConnected && !onBase && (
        <button
          className="px-4 py-2 bg-lime-400 text-black rounded"
          onClick={() => switchChain({ chainId: baseSepolia.id })}
        >
          Switch to Base Sepolia
        </button>
      )}

      {isConnected && onBase && address && (
        <div className="space-y-4">
          <div className="text-sm space-y-1">
            <p>Wallet: <span className="font-mono">{address}</span></p>
            <p>Policy enabled: {enabled ? "yes" : "no"}</p>
            <p>Delegated to PyreGuard: {isDelegated ? "yes" : "no"}</p>
            <p className="text-xs text-neutral-500">
              Guard: {PYRE_GUARD_BASE_SEPOLIA}
            </p>
          </div>

          <button
            className="px-4 py-2 bg-lime-400 text-black rounded disabled:opacity-50"
            disabled={isPending || enabled}
            onClick={enable}
          >
            {isPending ? "Confirm in wallet…" : "Enable autonomous cleaner"}
          </button>

          {!isDelegated && (
            <p className="text-xs text-neutral-400">
              After enabling the policy, delegate this wallet to PyreGuard via EIP-7702
              (cast send --auth or a 7702-capable wallet). Then any spam transfer or
              risky approval will be cleaned without further signatures.
            </p>
          )}

          {enabled && isDelegated && (
            <p className="text-lime-400 text-sm">
              Ready. Send a spam transfer or unlimited approval to this wallet to see the autonomous clean.
            </p>
          )}
        </div>
      )}
    </div>
  );
}
