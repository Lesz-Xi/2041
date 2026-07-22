import { useCallback, useRef, useSyncExternalStore } from "react";
import type { DesignState, DesignStore } from "./store.js";

/**
 * Subscribe to a slice of the store. The component re-renders only when the
 * selected value changes under `isEqual` (default `Object.is`). A cached-selection
 * ref keeps `getSnapshot` referentially stable to avoid `useSyncExternalStore`
 * tearing/infinite-loop on object selectors.
 */
export function useStoreSelector<S>(
	store: DesignStore,
	selector: (state: DesignState) => S,
	isEqual: (a: S, b: S) => boolean = Object.is,
): S {
	const cache = useRef<{ value: S } | null>(null);

	const getSnapshot = useCallback((): S => {
		const next = selector(store.getSnapshot());
		const prev = cache.current;
		if (prev && isEqual(prev.value, next)) {
			return prev.value;
		}
		cache.current = { value: next };
		return next;
	}, [store, selector, isEqual]);

	return useSyncExternalStore(store.subscribe, getSnapshot, getSnapshot);
}

/** Shallow array equality for list selectors. */
export function shallowArrayEqual<T>(a: readonly T[], b: readonly T[]): boolean {
	if (a === b) return true;
	if (a.length !== b.length) return false;
	for (let i = 0; i < a.length; i += 1) {
		if (a[i] !== b[i]) return false;
	}
	return true;
}
