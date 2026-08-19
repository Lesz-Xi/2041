import { useState } from "react";
import { postNative } from "../bridge/native.js";
import { Glyph } from "./Card.js";

/**
 * INPUT (top of the value spine): one clear choice — Upload HTML or Paste URL.
 * Upload imports a local file; URL mode hands the address to native, which loads
 * the page offscreen, scroll-captures each section, and extracts its system.
 */
export function InputBar({
	analyzing,
	canReset,
	onAnalyze,
	onCancel,
	onReset,
	statusDetail,
}: {
	analyzing: boolean;
	/** A reference is loaded (or being captured) — show the reset control. */
	canReset: boolean;
	onAnalyze: (url: string) => void;
	onCancel: () => void;
	/** Clear the loaded reference back to the empty default state. */
	onReset: () => void;
	/** Native's live detail for the in-progress run (host, then whatever the
	 * readiness/scroll-through pipeline reports) — shown verbatim so a long
	 * wait says what's actually happening instead of one static sentence. */
	statusDetail?: string;
}) {
	const [mode, setMode] = useState<"upload" | "url">("upload");
	const [url, setUrl] = useState("");

	const reset = () => {
		setUrl("");
		onReset();
	};

	return (
		<div className="input">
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
					className="input-primary"
					onClick={() => postNative({ action: "requestImport" })}
				>
					Choose an HTML reference…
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
								className="input-submit"
								disabled={url.trim().length === 0}
							>
								Analyze
							</button>
						)}
					</div>
					<p className="input-note label">
						{analyzing
							? statusDetail || "Loading the page and recording each section…"
							: "Aurelian loads the page, scroll-captures each section, and reads back its system."}
					</p>
				</form>
			)}
		</div>
	);
}
