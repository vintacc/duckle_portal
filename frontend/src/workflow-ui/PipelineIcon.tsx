// Same glyph as the Portal's pipeline icon (portal/frontend/src/components/icons.jsx): one icon for pipelines everywhere.
export default function PipelineIcon({ size = 14, className }: { size?: number; className?: string }) {
    return (
        <svg
            width={size}
            height={size}
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            strokeWidth="2"
            strokeLinecap="round"
            strokeLinejoin="round"
            className={className}
            aria-hidden="true"
        >
            <circle cx="5.5" cy="12" r="2.5" />
            <circle cx="18.5" cy="6" r="2.5" />
            <circle cx="18.5" cy="18" r="2.5" />
            <path d="M8 12h3.5M11.5 6v12M11.5 6H16M11.5 18H16" />
        </svg>
    );
}
