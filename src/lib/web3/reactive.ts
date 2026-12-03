import { parseAbi } from "viem";

/** Live Reactive Omni demo addresses (Base Sepolia + Lasna). */
export const PYRE_CLEANER_BASE_SEPOLIA =
  "0x268B8DD4c541419010Bd45A36Fb576738f086Aee" as const;

export const PYRE_GUARD_BASE_SEPOLIA =
  "0x9F220C9d986f031a0c8E64cfc8D83C288d794e50" as const;

export const PYRE_REACTIVE_LASNA =
  "0x41aFefbF800c177Ae7e5a4fB0bf54143DBcf56B5" as const;

/** Minimal ABI for the demo screen. */
export const pyreCleanerAbi = parseAbi([
  "function policyOf(address) view returns (bool enabled, bool burnUntrusted, bool revokeUnlimited)",
  "function isDelegated(address) view returns (bool)",
  "function guard() view returns (address)",
  "function setPolicy(bool enabled, bool burnUntrusted, bool revokeUnlimited)",
  "event PolicyUpdated(address indexed wallet, bool enabled, bool burnUntrusted, bool revokeUnlimited)",
  "event CleanExecuted(address indexed wallet, address indexed token, address spender, uint256 amount, bool isApproval, bool success)",
  "event CleanSkipped(address indexed wallet, address indexed token, address spender, bool isApproval, uint8 reason)",
]);
