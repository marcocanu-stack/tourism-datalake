<script>
	// Layout del cruscotto: layout standard di Evidence + caratteri del tema "Roma" (THEME.md).
	// Caratteri ospitati in locale (pacchetti @fontsource), nessuna richiesta a Google Fonts.
	import '@evidence-dev/tailwind/fonts.css';
	import '../app.css';
	import '@fontsource/cinzel/600.css';
	import '@fontsource-variable/source-serif-4';
	import '@fontsource-variable/inter';
	import { EvidenceDefaultLayout } from '@evidence-dev/core-components';
	export let data;
</script>

<EvidenceDefaultLayout
	{data}
	title="Turismo a Roma"
	homePageName="Home"
	builtWithEvidence={false}
	neverShowQueries={true}
>
	<slot slot="content" />
</EvidenceDefaultLayout>

<style>
	/* Testo e numeri: Inter con cifre tabellari. */
	:global(body) {
		font-family: 'Inter Variable', ui-sans-serif, system-ui, sans-serif;
		font-variant-numeric: tabular-nums;
	}
	/* Titoli di sezione: Source Serif 4. */
	:global(h1.markdown, h2.markdown, h3.markdown, article h1) {
		font-family: 'Source Serif 4 Variable', Georgia, serif;
	}
	/* Niente Title Case automatico di Evidence su menu e briciole: in italiano si usa la maiuscola solo iniziale. */
	:global(nav .capitalize, .capitalize) {
		text-transform: none;
	}
	/* Titolo del sito: Cinzel, solo per il nome del cruscotto (link nell'intestazione). */
	:global(header a.font-bold) {
		font-family: 'Cinzel', serif;
		font-weight: 600;
		letter-spacing: 0.04em;
		font-size: 1rem;
	}
</style>
