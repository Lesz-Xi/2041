import { InspectorApp } from "./components/InspectorApp.js";
import { DesignPanelProvider } from "./state/DesignPanelContext.js";

export function App() {
	return (
		<DesignPanelProvider>
			<InspectorApp />
		</DesignPanelProvider>
	);
}
