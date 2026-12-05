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
    label: "Callback (skipped: not yet delegated)",
    hash: "0x554138b4ed42b3ca826d3473baf2a385134bccdc7524b7e546431331b3ef1707",
    url: "https://sepolia.basescan.org/tx/0x554138b4ed42b3ca826d3473baf2a385134bccdc7524b7e546431331b3ef1707",
  },
  {
    label: "Autonomous burn (CleanExecuted)",
    hash: "0x3b5decf0ababb702797f36edb5e5b3438dd198726253a65d3ddad6029dbc6f61",
    url: "https://sepolia.basescan.org/tx/0x3b5decf0ababb702797f36edb5e5b3438dd198726253a65d3ddad6029dbc6f61",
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
    <div style={{ position: "fixed", inset: 0, background: "#000", color: "#fff", overflow: "auto", padding: "24px" }}>
      <div style={{ maxWidth: "560px", margin: "0 auto" }}>
        <h1 style={{ fontSize: "28px", marginBottom: "8px" }}>Pyre Reactive</h1>
        <p style={{ color: "#999", marginBottom: "24px", fontSize: "14px" }}>
          Autonomous spam / approval cleaner on Base Sepolia (demo).
        </p>

        {!isConnected && (
          <div>
            <p style={{ color: "#fbbf24", marginBottom: "12px" }}>Connect a wallet to continue.</p>
            <div style={{ display: "flex", flexWrap: "wrap", gap: "8px" }}>
              {connectors.length === 0 && <p style={{ color: "#666" }}>No wallets detected. Install MetaMask or use an injected wallet.</p>}
              {connectors.map((c) => (
                <button
                  key={c.id || c.name}
                  style={{ padding: "8px 16px", background: "#a3e635", color: "#000", border: "none", borderRadius: "6px", cursor: "pointer" }}
                  onClick={() => connect({ connector: c })}
                >
                  {c.name || "Wallet"}
                </button>
              ))}
            </div>
          </div>
        )}

        {isConnected && !onBase && (
          <button
            style={{ padding: "8px 16px", background: "#a3e635", color: "#000", border: "none", borderRadius: "6px", cursor: "pointer" }}
            onClick={() => switchChain({ chainId: baseSepolia.id })}
          >
            Switch to Base Sepolia
          </button>
        )}

        {isConnected && onBase && address && (
          <div>
            <div style={{ fontSize: "14px", marginBottom: "16px" }}>
              <p>Wallet: <span style={{ fontFamily: "monospace" }}>{address}</span></p>
              <p>Policy enabled: {enabled ? "yes" : "no"}</p>
              <p>Delegated to PyreGuard: {isDelegated ? "yes" : "no"}</p>
              <p style={{ fontSize: "12px", color: "#666" }}>Guard: {PYRE_GUARD_BASE_SEPOLIA}</p>
            </div>

            <button
              style={{ padding: "8px 16px", background: "#a3e635", color: "#000", border: "none", borderRadius: "6px", cursor: "pointer", opacity: (isPending || enabled) ? 0.5 : 1 }}
              disabled={isPending || enabled}
              onClick={enable}
            >
              {isPending ? "Confirm in wallet…" : "Enable autonomous cleaner"}
            </button>

            {!isDelegated && (
              <p style={{ fontSize: "12px", color: "#999", marginTop: "16px" }}>
                After enabling the policy, delegate this wallet to PyreGuard via EIP-7702
                (cast send --auth or a 7702-capable wallet). Then any spam transfer or
                risky approval will be cleaned without further signatures.
              </p>
            )}

            {enabled && isDelegated && (
              <p style={{ color: "#a3e635", fontSize: "14px", marginTop: "16px" }}>
                Ready, once PyreReactive watches this wallet (the owner calls watch() on Lasna).
                Then an incoming untrusted token is burned and an unlimited approval revoked, with
                no signature.
              </p>
            )}

            <div style={{ marginTop: "24px", paddingTop: "16px", borderTop: "1px solid #333" }}>
              <p style={{ fontSize: "12px", color: "#666", marginBottom: "8px" }}>Live proof (origin → reactive → callback)</p>
              <ul style={{ fontSize: "12px", listStyle: "none", padding: 0 }}>
                {PROOF.map((p) => (
                  <li key={p.hash} style={{ marginBottom: "4px" }}>
                    <a href={p.url} target="_blank" rel="noreferrer" style={{ color: "#a3e635" }}>
                      {p.label}
                    </a>
                    <span style={{ color: "#666", marginLeft: "8px", fontFamily: "monospace" }}>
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
