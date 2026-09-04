import { AURELIAN_A_MASK } from "../assets/aurelian-liquid-a.b64.js";

/**
 * Analyze loader: the Aurelian A as a masked metal field.
 * Mask is an inlined data URI. WKWebView file:// will not fetch a sibling
 * webp for -webkit-mask-image (failed mask = transparent black = nothing).
 */
export function AdmitMark() {
	const layerStyle = {
		WebkitMaskImage: `url("${AURELIAN_A_MASK}")`,
		maskImage: `url("${AURELIAN_A_MASK}")`,
		WebkitMaskSize: "contain",
		maskSize: "contain",
		WebkitMaskRepeat: "no-repeat",
		maskRepeat: "no-repeat",
		WebkitMaskPosition: "center",
		maskPosition: "center",
	};

	return (
		<div className="admit-mark" aria-hidden>
			<span className="admit-mark-layer admit-mark-layer--blue" style={layerStyle} />
			<span className="admit-mark-layer admit-mark-layer--red" style={layerStyle} />
			<span className="admit-mark-layer admit-mark-layer--metal" style={layerStyle} />
		</div>
	);
}
