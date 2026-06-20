import {
  ArrowRight,
  Check,
  Clipboard,
  File,
  Image as ImageIcon,
  Laptop,
  Lock,
} from "lucide-react";
import Image from "next/image";

const payloads = [
  { icon: Clipboard, label: "Clipboard", value: "ssh deploy@rayclip.io" },
  { icon: ImageIcon, label: "Screenshot", value: "Screenshot.png" },
  { icon: File, label: "File", value: "proposal.pdf" },
];

function MacWindow() {
  return (
    <div className="min-w-0 rounded-[6px] border border-divider bg-panel shadow-[0_2px_2px_rgba(0,0,0,0.04)]">
      <div className="flex items-center gap-1.5 border-b border-divider px-3 py-2">
        <span className="h-2.5 w-2.5 rounded-full bg-[#ff5f57]" />
        <span className="h-2.5 w-2.5 rounded-full bg-[#ffbd2e]" />
        <span className="h-2.5 w-2.5 rounded-full bg-[#28c840]" />
        <div className="ml-auto inline-flex items-center gap-1.5 text-[12px] leading-4 text-muted">
          <Laptop size={13} strokeWidth={2} />
          Mac
        </div>
      </div>

      <div className="space-y-2 p-3">
        <div className="rounded-[6px] border border-divider bg-panel-2 p-3">
          <p className="text-[12px] leading-4 text-muted-2">Copied Text</p>
          <p className="mt-2 font-mono text-[13px] leading-5 text-foreground">
            ssh deploy@rayclip.io
          </p>
        </div>
        <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
          {payloads.slice(1).map((payload) => {
            const Icon = payload.icon;
            return (
              <div
                key={payload.label}
                className="min-w-0 rounded-[6px] border border-divider bg-panel p-3"
              >
                <Icon size={15} strokeWidth={2} className="text-foreground" />
                <p className="mt-3 text-[12px] leading-4 text-muted-2">
                  {payload.label}
                </p>
                <p className="mt-1 truncate text-[13px] font-medium leading-5 text-foreground">
                  {payload.value}
                </p>
              </div>
            );
          })}
        </div>
      </div>
    </div>
  );
}

function AndroidPhone() {
  return (
    <div className="mx-auto w-[168px] rounded-[24px] border-[5px] border-foreground bg-foreground p-1 shadow-[0_2px_2px_rgba(0,0,0,0.04)]">
      <div className="overflow-hidden rounded-[18px] bg-background">
        <div className="flex h-7 items-center justify-center">
          <div className="h-1 w-12 rounded-full bg-[#0000001a]" />
        </div>
        <div className="space-y-2 px-3 pb-4">
          <div className="flex items-center gap-2 text-[12px] font-semibold leading-4 text-foreground">
            <Image
              src="/rayclip-icon.png"
              alt=""
              width={16}
              height={16}
              className="rounded-[4px]"
            />
            RayClip
          </div>
          <div className="rounded-[6px] border border-divider bg-panel p-3">
            <div className="flex items-center gap-2">
              <span className="flex h-5 w-5 items-center justify-center rounded-full bg-foreground text-background">
                <Check size={12} strokeWidth={3} />
              </span>
              <span className="text-[12px] font-medium leading-4 text-foreground">
                Clip Received
              </span>
            </div>
            <p className="mt-2 font-mono text-[11px] leading-4 text-muted">
              ssh deploy@rayclip.io
            </p>
          </div>
          <div className="rounded-[6px] bg-foreground px-3 py-2 text-center text-[12px] font-medium leading-4 text-background">
            Send to Mac
          </div>
        </div>
      </div>
    </div>
  );
}

function TransferPanel() {
  return (
    <div className="rounded-[6px] border border-divider bg-panel p-4">
      <div className="flex items-center justify-center">
        <div className="flex h-11 w-11 items-center justify-center rounded-[6px] border border-divider bg-panel-2">
          <Lock size={17} strokeWidth={2} className="text-foreground" />
        </div>
      </div>
      <p className="mt-4 text-center text-[13px] font-medium leading-5 text-foreground">
        Encrypted Transfer
      </p>
      <p className="mx-auto mt-1 max-w-[18ch] text-center text-[12px] leading-4 text-muted">
        Payloads are ciphertext before they leave either device.
      </p>

      <div className="mt-4 space-y-2">
        {payloads.map((payload) => {
          const Icon = payload.icon;
          return (
            <div
              key={payload.label}
              className="flex items-center gap-2 rounded-[6px] border border-divider bg-panel-2 px-2.5 py-2"
            >
              <Icon size={14} strokeWidth={2} className="shrink-0 text-foreground" />
              <span className="min-w-0 truncate text-[12px] leading-4 text-muted">
                {payload.value}
              </span>
            </div>
          );
        })}
      </div>
    </div>
  );
}

export function DeviceVisual() {
  return (
    <div
      className="mx-auto w-full max-w-[960px] overflow-hidden rounded-[6px] border border-divider bg-panel-2 p-3 text-left sm:p-4"
      aria-hidden="true"
    >
      <div className="grid min-w-0 gap-3 lg:grid-cols-[1.1fr_220px_0.75fr] lg:items-center">
        <MacWindow />

        <div className="grid grid-cols-[1fr_auto_1fr] items-center gap-3 lg:block">
          <div className="h-px bg-divider lg:hidden" />
          <ArrowRight size={18} strokeWidth={2} className="text-muted-2 lg:hidden" />
          <div className="h-px bg-divider lg:hidden" />
          <div className="hidden lg:block">
            <TransferPanel />
          </div>
        </div>

        <AndroidPhone />
      </div>

      <div className="mt-3 lg:hidden">
        <TransferPanel />
      </div>
    </div>
  );
}
