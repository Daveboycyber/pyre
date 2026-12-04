import { createFileRoute } from "@tanstack/react-router";
import { useAccount, useConnect, useReadContract, useWriteContract, useSwitchChain } from "wagmi";
import { baseSepolia } from "@/lib/web3/chain";
import {
  PYRE_CLEANER_BASE_SEPOLIA,
  PYRE_GUARD_BASE_SEPOLIA,
  pyreCleanerAbi,
} from "@/lib/web3/reactive";

export const Route = createFileRoute("/reactive")({
  component: ReactiveDemo,
});

const PROOF = [
  {
    label: "Origin Transfer",
    hash: "0x3be2fd7177b35ca3288a17e34336595aea000df216a53647fd15b906428a15f5",
    url: "https://sepolia.basescan.org/tx/0x3be2fd7177b35ca3288a17e34336595aea000df216a53647fd15b906428a15f5",
  },
  {
    label: "Reactive execution (Lasna)",
    hash: "0xb1f4a4d4beff5cefbe962328242a538a8176e0cfc7388953e02869e4ade96acb",
    url: "https://lasna.reactscan.net/tx/0xb1f4a4d4beff5cefbe962328242a538a8176e0cfc7388953e02869e4ade96acb",
  },
  {
    label: "Callback",
    hash: "0x554138b4ed42b3ca826d3473baf2a385134bccdc7524b7e546431331b3ef1707",
    url: "https://sepolia.basescan.org/tx/0x554138b4ed42b3ca826d3473baf2a385134bccdc7524b7e546431331b3ef1707",
  },
];

function ReactiveDemo() {
  const { address, isConnected, chain } = useAccount();
  const { connect, connectors } = useConnect();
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
    <div className="fixed inset-0 bg-black text-white overflow-auto">
      <div className="max-w-xl mx-auto p-6">
        <h1 className="text-3xl font-serif mb-2">Pyre Reactive</h1>
        <p className="text-sm text-neutral-400 mb-6">
          Autonomous spam / approval cleaner on Base Sepolia (demo).
        </p>

        {!isConnected && (
          <div className="space-y-3">
            <p className="text-amber-400">Connect a wallet to continue.</p>
            <div className="flex flex-wrap gap-2">
              {connectors.map((c) => (
                <button
                  key={c.uid}
                  className="px-4 py-2 bg-lime-400 text-black rounded text-sm"
                  onClick={() => connect({ connector: c })}
                >
                  {c.name}
                </button>
              ))}
            </div>
          </div>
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

            <div className="pt-4 border-t border-neutral-800">
              <p className="text-xs text-neutral-500 mb-2">Live proof (origin → reactive → callback)</p>
              <ul className="text-xs space-y-1">
                {PROOF.map((p) => (
                  <li key={p.hash}>
                    <a href={p.url} target="_blank" rel="noreferrer" className="text-lime-400 hover:underline">
                      {p.label}
                    </a>
                    <span className="text-neutral-500 ml-1 font-mono">
                      {p.hash.slice(0, 10)}…{p.hash.slice(-6)}
                    </span>
                  </li>
                ))}
              </ul>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
