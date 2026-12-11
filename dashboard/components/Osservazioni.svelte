<!--
	Box "Osservazioni" sotto grafici, tabelle e numeri chiave (THEME.md, "Regole d'uso": box osservazioni = accento ocra).

	Uso:
		<Osservazioni data={oss_presenze}/>
	`data` è una query con le colonne `testo` (frase già formattata in SQL) e, facoltativa, `ordine`.
	Le righe con `testo` nullo o vuoto sono scartate: in SQL basta che la frase diventi NULL (con `||`
	un valore nullo annulla tutta la frase) per nasconderla quando non ha senso per la selezione.
	Se non resta nessuna riga il box non viene mostrato. Uno slot facoltativo accetta punti scritti a mano.

	Colori: bordo sinistro nell'accento del tema (`--accent`), sfondo con una tinta leggera dell'accento,
	testo nei colori del testo (`--base-content`), mai in ocra. Le variabili CSS sono generate da Evidence
	(@evidence-dev/tailwind, createVarsForColors) per il tema chiaro e scuro di evidence.config.yaml.
-->
<script>
	import { onDestroy } from 'svelte';
	import { Query } from '@evidence-dev/sdk/usql';

	/** Query (o array di righe) con le colonne `testo` e, facoltativa, `ordine`. */
	export let data = undefined;
	export let title = 'Osservazioni';

	let righe = [];
	let unsub = () => {};

	const pulisci = (rows) =>
		(rows ?? [])
			.filter(
				(r) =>
					r &&
					typeof r.testo === 'string' &&
					r.testo.trim() !== '' &&
					// difesa: mai mostrare valori mancanti finiti nel testo
					!/\b(undefined|NaN|null)\b/.test(r.testo)
			)
			.sort((a, b) => (Number(a.ordine) || 0) - (Number(b.ordine) || 0))
			.map((r) => r.testo.trim());

	$: if (Query.isQuery(data)) {
		data.fetch();
		unsub();
		unsub = data.subscribe((q) => {
			righe = q && q.dataLoaded && !q.error ? pulisci(Array.from(q)) : [];
		});
	} else {
		unsub();
		righe = Array.isArray(data) ? pulisci(data) : [];
	}

	onDestroy(() => unsub());
</script>

{#if righe.length > 0 || $$slots.default}
	<aside class="osservazioni" aria-label={title}>
		<p class="osservazioni-titolo">{title}</p>
		<ul>
			{#each righe as testo}
				<li>{testo}</li>
			{/each}
			<slot />
		</ul>
	</aside>
{/if}

<style>
	.osservazioni {
		margin: 0.75rem 0 1.75rem;
		padding: 0.7rem 1rem 0.75rem 1rem;
		border-left: 4px solid var(--accent);
		border-radius: 0 0.25rem 0.25rem 0;
		background: color-mix(in srgb, var(--accent) 10%, transparent);
		color: var(--base-content);
		font-size: 0.9rem;
		line-height: 1.45;
	}
	.osservazioni-titolo {
		margin: 0 0 0.3rem;
		font-size: 0.75rem;
		font-weight: 600;
		letter-spacing: 0.06em;
		text-transform: uppercase;
		color: var(--base-content);
	}
	.osservazioni ul {
		margin: 0;
		padding-left: 1.1rem;
		list-style: disc;
	}
	.osservazioni li {
		margin: 0.15rem 0;
	}
	.osservazioni li::marker {
		color: var(--base-content-muted);
	}
</style>
