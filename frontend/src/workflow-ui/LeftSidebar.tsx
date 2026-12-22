import { useEffect, useState, type ReactNode } from 'react';
import { isWebBackend } from '../web-fs';
import { useTranslation } from 'react-i18next';
import { Boxes, FolderTree, GitBranch } from 'lucide-react';
import Palette from './Palette';
import ProjectTree from './ProjectTree';
import type { RepoItem } from '../repo-types';

type SideTab = 'project' | 'palette' | 'git';

type Props = {
    repoItems: RepoItem[];
    activeJobId: string;
    openJobIds: Set<string>;
    onOpenPipeline: (id: string) => void;
    onOpenItem: (item: RepoItem) => void;
    onNewPipeline: (parentId: string) => void;
    onNewFolder: (parentId: string) => void;
    onNewConnection: (parentId: string) => void;
    /** Undefined in the web editor, where the engine-side translator is unreachable. */
    onImportJob?: () => void;
    onOpenRecycleBin?: () => void;
    onNewContext: (parentId: string) => void;
    onNewDocument: (parentId: string) => void;
    onNewRoutine: (parentId: string) => void;
    onNewDive: (parentId: string) => void;
    onNewDashboard: (parentId: string) => void;
    onRenameRepoItem: (id: string, newName: string) => void;
    onDuplicateRepoItem: (id: string) => void;
    onDeleteRepoItem: (id: string) => void;
    onMoveRepoItem: (id: string, newParentId: string) => void;
    onSchedulePipeline: (id: string) => void;
    onBackfillPipeline: (id: string) => void;
    onBuildPipeline: (id: string) => void;
    onDocumentPipeline: (id: string) => void;
    onDeployPipeline?: (id: string) => void;
    /** DataPlatform: Git panel shown as a third tab (web editor with «Collabora» only). */
    gitPanel?: ReactNode;
    /** Bumped to switch to the Git tab (e.g. from the home launcher). */
    gitRequest?: number;
    /** DataPlatform (D186): changes published to Development that the working copy could not receive. */
    gitBehind?: number;
};

export default function LeftSidebar({
    repoItems,
    activeJobId,
    openJobIds,
    onOpenPipeline,
    onOpenItem,
    onNewPipeline,
    onNewFolder,
    onNewConnection,
    onImportJob,
    onOpenRecycleBin,
    onNewContext,
    onNewDocument,
    onNewRoutine,
    onNewDive,
    onNewDashboard,
    onRenameRepoItem,
    onDuplicateRepoItem,
    onDeleteRepoItem,
    onMoveRepoItem,
    onSchedulePipeline,
    onBackfillPipeline,
    onBuildPipeline,
    onDocumentPipeline,
    onDeployPipeline,
    gitPanel,
    gitRequest,
    gitBehind = 0,
}: Props) {
    const { t } = useTranslation();
    // Modified by Ethica System for DataPlatform: the web editor opens on the project tree, the desktop on the components.
    const [tab, setTab] = useState<SideTab>(isWebBackend() ? 'project' : 'palette');
    useEffect(() => { if (gitRequest) setTab('git'); }, [gitRequest]);

    return (
        <aside className="left-sidebar" data-tour="palette">
            <div className="left-sidebar-tabs" role="tablist" aria-label={t('sidebar.ariaLabel')}>
                <button
                    type="button"
                    role="tab"
                    aria-selected={tab === 'project'}
                    className="left-sidebar-tab"
                    onClick={() => setTab('project')}
                >
                    <FolderTree className="left-sidebar-tab-icon" size={13} aria-hidden="true" />
                    {t('sidebar.project')}
                </button>
                <button
                    type="button"
                    role="tab"
                    aria-selected={tab === 'palette'}
                    className="left-sidebar-tab"
                    onClick={() => setTab('palette')}
                >
                    <Boxes className="left-sidebar-tab-icon" size={13} aria-hidden="true" />
                    {t('sidebar.components')}
                </button>
                {gitPanel ? (
                    <button
                        type="button"
                        role="tab"
                        aria-selected={tab === 'git'}
                        className="left-sidebar-tab"
                        onClick={() => setTab('git')}
                    >
                        <GitBranch className="left-sidebar-tab-icon" size={13} aria-hidden="true" />
                        Git
                    </button>
                ) : null}
            </div>
            <div className="left-sidebar-body">
                {tab === 'git' && gitPanel ? (
                    gitPanel
                ) : tab === 'palette' ? (
                    <Palette />
                ) : (<>
                    {gitPanel && gitBehind > 0 ? (
                        <p className="repo-behind" role="status">
                            {t('sidebar.behind', { count: gitBehind })}{' '}
                            <button type="button" onClick={() => setTab('git')}>{t('sidebar.behindOpen')}</button>
                        </p>
                    ) : null}
                    <ProjectTree
                        items={repoItems}
                        activeJobId={activeJobId}
                        openJobIds={openJobIds}
                        onOpenPipeline={onOpenPipeline}
                        onOpenItem={onOpenItem}
                        onNewPipeline={onNewPipeline}
                        onNewFolder={onNewFolder}
                        onNewConnection={onNewConnection}
                        onImportJob={onImportJob}
                        onOpenRecycleBin={onOpenRecycleBin}
                        onNewContext={onNewContext}
                        onNewDocument={onNewDocument}
                        onNewRoutine={onNewRoutine}
                        onNewDive={onNewDive}
                        onNewDashboard={onNewDashboard}
                        onRename={onRenameRepoItem}
                        onDuplicate={onDuplicateRepoItem}
                        onDelete={onDeleteRepoItem}
                        onMove={onMoveRepoItem}
                        onSchedulePipeline={onSchedulePipeline}
                        onBackfillPipeline={onBackfillPipeline}
                        onBuildPipeline={onBuildPipeline}
                        onDocumentPipeline={onDocumentPipeline}
                        onDeployPipeline={onDeployPipeline}
                    />
                </>)}
            </div>
        </aside>
    );
}
