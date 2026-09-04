import { useState } from "react";
import { postNative } from "../bridge/native.js";
import { phaseFor } from "./AdmitRead.js";
import { Glyph } from "./Card.js";

/**
 * INPUT: one clear choice — Upload HTML or Paste URL.
 * Empty: the admit surface is the panel's object. Captured: compact chrome
 * above the rack.
 */
export function InputBar({
	variant = "compact",
	analyzing,
	canReset,
	onAnalyze,
	onCancel,
	onReset,
	status,
	statusDetail,
}: {
	variant?: "compact" | "instrument";
	analyzing: boolean;
	/** A reference is loaded (or being captured) — show the reset control. */
	canReset: boolean;
	onAnalyze: (url: string) => void;
	onCancel: () => void;
	/** Clear the loaded reference back to the empty default state. */
	onReset: () => void;
	status?: string;
	/** Native's live detail for the in-progress run (host, then whatever the
	 * readiness/scroll-through pipeline reports) — shown verbatim so a long
	 * wait says what's actually happening instead of one static sentence. */
	statusDetail?: string;
}) {
	const [mode, setMode] = useState<"upload" | "url">("upload");
	const [url, setUrl] = useState("");
	const instrument = variant === "instrument";
	const readPhase = phaseFor(analyzing, status, statusDetail);

	const reset = () => {
		setUrl("");
		onReset();
	};

	return (
		<div
			className={instrument ? "input input--instrument" : "input"}
			aria-busy={readPhase !== null}
		>
			<div className="input-top">
				<div className="input-modes" role="tablist" aria-label="Reference source">
					<button
						type="button"
						role="tab"
						aria-selected={mode === "upload"}
						className={`input-mode${mode === "upload" ? " input-mode--active" : ""}`}
						onClick={() => setMode("upload")}
					>
						Upload HTML
					</button>
					<button
						type="button"
						role="tab"
						aria-selected={mode === "url"}
						className={`input-mode${mode === "url" ? " input-mode--active" : ""}`}
						onClick={() => setMode("url")}
					>
						Paste URL
					</button>
				</div>
				{canReset ? (
					<button
						type="button"
						className="input-reset"
						onClick={reset}
						aria-label="Reset reference"
						title="Reset — clear the loaded reference"
					>
						<Glyph name="reset" />
					</button>
				) : null}
			</div>

			{mode === "upload" ? (
				<button
					type="button"
					className={
						instrument ? "input-primary input-primary--fill" : "input-primary"
					}
					onClick={() => postNative({ action: "requestImport" })}
				>
					Choose HTML…
				</button>
			) : (
				<form
					className="input-url"
					onSubmit={(e) => {
						e.preventDefault();
						const u = url.trim();
						if (u && !analyzing) onAnalyze(u);
					}}
				>
					<div className="input-url-row">
						<input
							type="url"
							className="input-field"
							placeholder="https://example.com"
							value={url}
							onChange={(e) => setUrl(e.currentTarget.value)}
							spellCheck={false}
							disabled={analyzing}
						/>
						{analyzing ? (
							<button type="button" className="input-submit" onClick={onCancel}>
								Cancel
							</button>
						) : (
							<button
								type="submit"
								className={
									instrument
										? "input-submit input-submit--fill"
										: "input-submit"
								}
								disabled={url.trim().length === 0}
							>
								Analyze
							</button>
						)}
					</div>
					{analyzing && !instrument ? (
						<p className="input-note label">
							{statusDetail || "Loading the page and recording each section…"}
						</p>
					) : !instrument ? (
						<p className="input-note label">
							Aurelian loads the page, scroll-captures each section, and reads
							back its system.
						</p>
					) : null}
				</form>
			)}
			{instrument && !readPhase ? (
				<p className="admit-yield label">
					Palette · Type · Spacing · Components
				</p>
			) : null}
		</div>
	);
}
