(() => {
    'use strict';

    const hud = document.getElementById('skills-hud');
    const menu = document.getElementById('skills-menu');
    const content = document.getElementById('view-content');
    const menuTabs = document.getElementById('menu-tabs');
    const closeButton = document.getElementById('close-button');
    const refreshButton = document.getElementById('refresh-button');

    const state = {
        snapshot: null,
        change: null,
        menuOpen: false,
        hudVisible: false,
        preview: false,
        previewSkill: null,
        paused: false,
        activeView: 'overview',
        selectedSkill: null,
        category: 'all',
        preferences: {
            hudEnabled: true,
            hudScale: 1,
            hudOpacity: 0.9,
            compactHud: false,
            reducedMotion: false
        }
    };

    const viewMeta = {
        overview: ['PROFESSION RECORD', 'Overview'],
        skills: ['PROFESSION CATALOGUE', 'Skills'],
        perks: ['MILESTONE BENEFITS', 'Perks'],
        certifications: ['PROFESSION CREDENTIALS', 'Certifications'],
        activity: ['RECENT PROGRESSION', 'Activity'],
        settings: ['DISPLAY PREFERENCES', 'Settings']
    };

    const number = (value, fallback = 0) => {
        const parsed = Number(value);
        return Number.isFinite(parsed) ? parsed : fallback;
    };

    const clamp = (value, minimum, maximum) => Math.max(minimum, Math.min(maximum, number(value, minimum)));
    const formatNumber = (value) => Math.max(0, Math.floor(number(value))).toLocaleString('en-US');
    const titleCase = (value) => String(value || '').replace(/[_-]+/g, ' ').replace(/\b\w/g, (letter) => letter.toUpperCase());

    const create = (tag, className, text) => {
        const node = document.createElement(tag);
        if (className) node.className = className;
        if (text !== undefined && text !== null) node.textContent = String(text);
        return node;
    };

    const post = async (endpoint, payload = {}) => {
        if (typeof GetParentResourceName !== 'function') return null;
        try {
            const response = await fetch(`https://${GetParentResourceName()}/${endpoint}`, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json; charset=UTF-8' },
                body: JSON.stringify(payload)
            });
            return await response.json();
        } catch (_) {
            return null;
        }
    };

    const skills = () => Array.isArray(state.snapshot?.skills) ? state.snapshot.skills : [];
    const skillByName = (name) => skills().find((skill) => skill.name === name) || null;

    const activeSkill = () => {
        const selected = skillByName(state.selectedSkill);
        if (selected) return selected;
        const primary = skillByName(state.snapshot?.primarySkill);
        if (primary) return primary;
        return skills().find((skill) => skill.currentJob) || skills()[0] || null;
    };

    const hudSkill = () => {
        if (state.preview && state.previewSkill) {
            const preview = skillByName(state.previewSkill);
            if (preview) return preview;
        }
        return activeSkill();
    };

    const xpText = (skill) => {
        if (!skill) return '0 / 0 XP';
        if (skill.isMaxLevel) return 'MAX LEVEL';
        return `${formatNumber(skill.xpIntoLevel)} / ${formatNumber(skill.xpForNextLevel)} XP`;
    };

    const changeText = (skill) => {
        const change = state.change;
        if (!skill || !change || change.skill !== skill.name) return '';
        if (change.levelUp) return `LEVEL ${number(change.newLevel, skill.level)}`;
        const delta = Math.floor(number(change.delta));
        return delta === 0 ? '' : `${delta > 0 ? '+' : ''}${delta} XP`;
    };

    const applyPreferences = () => {
        const preferences = state.preferences || {};
        document.documentElement.style.setProperty('--hud-scale', String(clamp(preferences.hudScale, 0.75, 1.35)));
        document.documentElement.style.setProperty('--hud-opacity', String(clamp(preferences.hudOpacity, 0.45, 1)));
        document.body.classList.toggle('compact-hud', preferences.compactHud === true);
        document.body.classList.toggle('reduced-motion', preferences.reducedMotion === true);
    };

    const renderHud = () => {
        const skill = hudSkill();
        const currentJob = state.snapshot?.currentJob;
        const visible = state.hudVisible && !state.paused && Boolean(state.snapshot) && Boolean(skill);

        document.getElementById('hud-title').textContent = state.snapshot?.settings?.title || 'NODE7 SKILLS';
        document.getElementById('hud-subtitle').textContent = state.snapshot?.settings?.subtitle || 'JOB PROFICIENCY';
        document.getElementById('hud-short').textContent = skill?.short || 'SKL';
        document.getElementById('hud-skill-name').textContent = skill?.label || 'NO ACTIVE SKILL';
        document.getElementById('hud-rank').textContent = String(skill?.rank || 'NOVICE').toUpperCase();
        document.getElementById('hud-level').textContent = `LVL ${number(skill?.level, 1)}`;
        document.getElementById('hud-progress-fill').style.width = `${clamp(skill?.progress, 0, 100)}%`;
        document.getElementById('hud-xp').textContent = xpText(skill);
        document.getElementById('hud-change').textContent = changeText(skill);
        document.getElementById('hud-job').textContent = String(currentJob?.label || 'NO JOB').toUpperCase();

        const next = skill?.nextUnlock;
        document.getElementById('hud-next').textContent = next
            ? `NEXT UNLOCK · LVL ${number(next.level, 1)} · ${String(next.label).toUpperCase()}`
            : 'ALL MILESTONES UNLOCKED';

        hud.classList.toggle('visible', visible);
        hud.setAttribute('aria-hidden', visible ? 'false' : 'true');
    };

    const appendProgress = (parent, skill, className = '') => {
        const track = create('div', `progress-track${className ? ` ${className}` : ''}`);
        const fill = create('span');
        fill.style.width = `${clamp(skill?.progress, 0, 100)}%`;
        track.appendChild(fill);
        parent.appendChild(track);
        return track;
    };

    const statCard = (label, value) => {
        const card = create('article', 'stat-card');
        card.appendChild(create('span', '', label));
        card.appendChild(create('strong', '', value));
        return card;
    };

    const renderStatsGrid = () => {
        const summary = state.snapshot?.summary || {};
        const grid = create('div', 'stats-grid');
        grid.appendChild(statCard('TOTAL XP', formatNumber(summary.totalXP)));
        grid.appendChild(statCard('AVERAGE LEVEL', number(summary.averageLevel, 1).toFixed(1)));
        grid.appendChild(statCard('WORK ACTIONS', formatNumber(summary.totalActions)));
        grid.appendChild(statCard('CERTIFICATIONS', `${number(summary.unlockedCertifications)} / ${number(summary.totalCertifications)}`));
        return grid;
    };

    const renderSkillCard = (skill) => {
        const card = create('button', `skill-card${skill.currentJob ? ' current-job' : ''}${state.selectedSkill === skill.name ? ' selected' : ''}`);
        card.type = 'button';
        card.dataset.skillSelect = skill.name;
        card.dataset.nav = '';

        const heading = create('div', 'card-heading');
        heading.appendChild(create('div', 'card-seal', skill.short || 'SKL'));
        heading.appendChild(create('div', 'card-level', `LVL ${number(skill.level, 1)}`));
        card.appendChild(heading);
        card.appendChild(create('div', 'card-name', skill.label || skill.name));
        card.appendChild(create('div', 'card-rank', String(skill.rank || 'Novice').toUpperCase()));
        appendProgress(card, skill, 'card-progress');

        const xp = create('div', 'card-xp');
        xp.appendChild(create('span', '', xpText(skill)));
        xp.appendChild(create('span', '', `${Math.round(number(skill.progress))}%`));
        card.appendChild(xp);
        return card;
    };

    const sectionHeading = (title, label) => {
        const heading = create('div', 'section-heading');
        heading.appendChild(create('h2', '', title));
        heading.appendChild(create('span', '', label));
        return heading;
    };

    const renderActivityRow = (entry) => {
        const row = create('article', 'activity-row');
        row.appendChild(create('div', 'activity-seal', entry.short || 'SKL'));

        const copy = create('div', 'activity-copy');
        copy.appendChild(create('div', 'activity-name', entry.label || titleCase(entry.skill)));
        copy.appendChild(create('div', 'activity-reason', `${titleCase(entry.reason)} · ${entry.createdAt || 'Recent'}`));
        row.appendChild(copy);

        const delta = Math.floor(number(entry.delta));
        row.appendChild(create('div', `activity-delta${delta < 0 ? ' negative' : ''}`, `${delta > 0 ? '+' : ''}${delta} XP`));
        return row;
    };

    const renderOverview = () => {
        const fragment = document.createDocumentFragment();
        const skill = activeSkill();

        if (!skill) {
            fragment.appendChild(create('div', 'empty-state', 'NO SKILLS AVAILABLE'));
            return fragment;
        }

        const heroGrid = create('div', 'hero-grid');
        const hero = create('article', 'hero-card');
        hero.dataset.seal = skill.short || 'SKL';
        hero.appendChild(create('div', 'hero-label', skill.currentJob ? 'CURRENT JOB SKILL' : 'SELECTED SKILL'));
        hero.appendChild(create('div', 'hero-name', skill.label));
        hero.appendChild(create('div', 'hero-description', skill.description));

        const heroProgress = create('div', 'hero-progress');
        const progressHeading = create('div', 'progress-heading');
        progressHeading.appendChild(create('span', '', `${String(skill.rank).toUpperCase()} · LVL ${skill.level}`));
        progressHeading.appendChild(create('strong', '', xpText(skill)));
        heroProgress.appendChild(progressHeading);
        appendProgress(heroProgress, skill);
        hero.appendChild(heroProgress);
        heroGrid.appendChild(hero);

        const next = create('article', 'next-unlock-card');
        next.appendChild(create('div', 'eyebrow', 'NEXT MILESTONE'));
        if (skill.nextUnlock) {
            next.appendChild(create('div', 'next-unlock-level', `LVL ${skill.nextUnlock.level}`));
            next.appendChild(create('div', 'next-unlock-name', skill.nextUnlock.label));
            next.appendChild(create('div', 'next-unlock-desc', skill.nextUnlock.description || 'Profession milestone.'));
        } else {
            next.appendChild(create('div', 'next-unlock-level', 'MAX'));
            next.appendChild(create('div', 'next-unlock-name', 'All Milestones Earned'));
            next.appendChild(create('div', 'next-unlock-desc', 'This profession has no remaining configured unlocks.'));
        }
        heroGrid.appendChild(next);
        fragment.appendChild(heroGrid);
        fragment.appendChild(renderStatsGrid());

        const current = skills().filter((entry) => entry.currentJob);
        const section = create('section', 'section-block');
        section.appendChild(sectionHeading('Current Profession', `${current.length || 0} ASSIGNED`));
        const grid = create('div', 'skill-grid');
        (current.length ? current : skills().slice(0, 3)).forEach((entry) => grid.appendChild(renderSkillCard(entry)));
        section.appendChild(grid);
        fragment.appendChild(section);

        const activity = Array.isArray(state.snapshot?.activity) ? state.snapshot.activity.slice(0, 5) : [];
        const activitySection = create('section', 'section-block');
        activitySection.appendChild(sectionHeading('Recent Activity', `${activity.length} ENTRIES`));
        const activityList = create('div', 'activity-list');
        if (activity.length) activity.forEach((entry) => activityList.appendChild(renderActivityRow(entry)));
        else activityList.appendChild(create('div', 'empty-state', 'NO RECENT SKILL ACTIVITY'));
        activitySection.appendChild(activityList);
        fragment.appendChild(activitySection);
        return fragment;
    };

    const renderSkillDetail = (skill) => {
        const detail = create('aside', 'skill-detail');
        if (!skill) {
            detail.appendChild(create('div', 'empty-state', 'SELECT A SKILL'));
            return detail;
        }

        detail.appendChild(create('div', 'card-seal', skill.short || 'SKL'));
        detail.appendChild(create('div', 'detail-title', skill.label));
        detail.appendChild(create('div', 'detail-copy', skill.description));

        const list = create('div', 'detail-list');
        const lines = [
            ['LEVEL', `${skill.level} / ${skill.maxLevel}`],
            ['RANK', String(skill.rank).toUpperCase()],
            ['TOTAL XP', formatNumber(skill.xp)],
            ['ACTIONS', formatNumber(skill.actions)],
            ['MODIFIER', `${number(skill.modifier, 1).toFixed(3)}x`],
            ['NEXT UNLOCK', skill.nextUnlock ? `LVL ${skill.nextUnlock.level}` : 'COMPLETE']
        ];
        lines.forEach(([label, value]) => {
            const line = create('div', 'detail-line');
            line.appendChild(create('span', '', label));
            line.appendChild(create('strong', '', value));
            list.appendChild(line);
        });
        detail.appendChild(list);
        return detail;
    };

    const renderSkills = () => {
        const fragment = document.createDocumentFragment();
        const categoryBar = create('div', 'category-bar');
        const all = create('button', `category-button${state.category === 'all' ? ' active' : ''}`, 'All');
        all.type = 'button';
        all.dataset.category = 'all';
        all.dataset.nav = '';
        categoryBar.appendChild(all);

        const used = new Set(skills().map((skill) => skill.category));
        (state.snapshot?.categories || []).filter((category) => used.has(category.name)).forEach((category) => {
            const button = create('button', `category-button${state.category === category.name ? ' active' : ''}`, category.label);
            button.type = 'button';
            button.dataset.category = category.name;
            button.dataset.nav = '';
            categoryBar.appendChild(button);
        });
        fragment.appendChild(categoryBar);

        const filtered = state.category === 'all' ? skills() : skills().filter((skill) => skill.category === state.category);
        if (!filtered.some((skill) => skill.name === state.selectedSkill)) state.selectedSkill = filtered[0]?.name || null;

        const layout = create('div', 'skills-layout');
        const grid = create('div', 'skill-grid');
        filtered.forEach((skill) => grid.appendChild(renderSkillCard(skill)));
        if (!filtered.length) grid.appendChild(create('div', 'empty-state', 'NO SKILLS IN THIS CATEGORY'));
        layout.appendChild(grid);
        layout.appendChild(renderSkillDetail(skillByName(state.selectedSkill)));
        fragment.appendChild(layout);
        return fragment;
    };

    const renderUnlockCard = (unlock, skill, type) => {
        const card = create('article', `unlock-card${unlock.unlocked ? '' : ' locked'}`);
        const top = create('div', 'unlock-top');
        top.appendChild(create('div', 'unlock-level', `LVL ${unlock.level}`));
        top.appendChild(create('div', 'unlock-state', unlock.unlocked ? 'UNLOCKED' : 'LOCKED'));
        card.appendChild(top);
        card.appendChild(create('div', 'unlock-name', unlock.label));
        card.appendChild(create('div', 'unlock-skill', `${skill.label} · ${type}`));
        card.appendChild(create('div', 'unlock-description', unlock.description || 'Profession milestone.'));
        return card;
    };

    const renderUnlocks = (field, typeLabel) => {
        const fragment = document.createDocumentFragment();
        const grid = create('div', 'unlock-grid');
        let count = 0;
        skills().forEach((skill) => {
            (skill[field] || []).forEach((unlock) => {
                grid.appendChild(renderUnlockCard(unlock, skill, typeLabel));
                count += 1;
            });
        });
        if (!count) grid.appendChild(create('div', 'empty-state', `NO ${typeLabel.toUpperCase()} CONFIGURED`));
        fragment.appendChild(grid);
        return fragment;
    };

    const renderActivity = () => {
        const fragment = document.createDocumentFragment();
        const list = create('div', 'activity-list');
        const activity = Array.isArray(state.snapshot?.activity) ? state.snapshot.activity : [];
        if (activity.length) activity.forEach((entry) => list.appendChild(renderActivityRow(entry)));
        else list.appendChild(create('div', 'empty-state', 'NO RECENT SKILL ACTIVITY'));
        fragment.appendChild(list);
        return fragment;
    };

    const settingToggle = (key, name, description, checked) => {
        const card = create('article', 'setting-card');
        const row = create('div', 'setting-row');
        const text = create('div');
        text.appendChild(create('div', 'setting-name', name));
        text.appendChild(create('div', 'setting-description', description));
        row.appendChild(text);

        const label = create('label', 'toggle');
        const input = create('input');
        input.type = 'checkbox';
        input.checked = checked === true;
        input.dataset.setting = key;
        input.dataset.nav = '';
        label.appendChild(input);
        label.appendChild(create('span'));
        row.appendChild(label);
        card.appendChild(row);
        return card;
    };

    const settingRange = (key, name, description, value, minimum, maximum, step, suffix) => {
        const card = create('article', 'setting-card');
        const row = create('div', 'setting-row');
        const text = create('div');
        text.appendChild(create('div', 'setting-name', name));
        text.appendChild(create('div', 'setting-description', description));
        row.appendChild(text);

        const wrap = create('div', 'range-wrap');
        const input = create('input');
        input.type = 'range';
        input.min = String(minimum);
        input.max = String(maximum);
        input.step = String(step);
        input.value = String(value);
        input.dataset.setting = key;
        input.dataset.nav = '';
        input.dataset.suffix = suffix;
        wrap.appendChild(input);
        wrap.appendChild(create('div', 'range-value', `${Math.round(number(value) * (suffix === '%' ? 100 : 100))}${suffix}`));
        row.appendChild(wrap);
        card.appendChild(row);
        return card;
    };

    const renderSettings = () => {
        const fragment = document.createDocumentFragment();
        const list = create('div', 'settings-list');
        list.appendChild(settingToggle('hudEnabled', 'Passive Skill HUD', 'Show the middle-right current profession display while playing.', state.preferences.hudEnabled));
        list.appendChild(settingToggle('compactHud', 'Compact HUD', 'Hide secondary HUD information and reduce its footprint.', state.preferences.compactHud));
        list.appendChild(settingToggle('reducedMotion', 'Reduced Motion', 'Disable UI transitions and progress animations.', state.preferences.reducedMotion));
        list.appendChild(settingRange('hudScale', 'HUD Scale', 'Change the size of the passive display.', state.preferences.hudScale, 0.75, 1.35, 0.05, '%'));
        list.appendChild(settingRange('hudOpacity', 'HUD Opacity', 'Change the transparency of the passive display.', state.preferences.hudOpacity, 0.45, 1, 0.05, '%'));

        const resetCard = create('article', 'setting-card');
        const resetRow = create('div', 'setting-row');
        const resetText = create('div');
        resetText.appendChild(create('div', 'setting-name', 'Reset Display Settings'));
        resetText.appendChild(create('div', 'setting-description', 'Restore the defaults configured by NODE7.'));
        resetRow.appendChild(resetText);
        const reset = create('button', 'reset-button', 'RESET');
        reset.type = 'button';
        reset.dataset.resetSettings = '';
        reset.dataset.nav = '';
        resetRow.appendChild(reset);
        resetCard.appendChild(resetRow);
        list.appendChild(resetCard);
        fragment.appendChild(list);
        return fragment;
    };

    const renderView = () => {
        content.replaceChildren();
        let view;
        switch (state.activeView) {
            case 'skills': view = renderSkills(); break;
            case 'perks': view = renderUnlocks('perks', 'Perk'); break;
            case 'certifications': view = renderUnlocks('certifications', 'Certification'); break;
            case 'activity': view = renderActivity(); break;
            case 'settings': view = renderSettings(); break;
            default: view = renderOverview(); break;
        }
        content.appendChild(view);
    };

    const renderMenu = () => {
        const snapshot = state.snapshot;
        const summary = snapshot?.summary || {};
        const meta = viewMeta[state.activeView] || viewMeta.overview;
        const visible = state.menuOpen && !state.paused && Boolean(snapshot);

        document.getElementById('menu-title').textContent = snapshot?.settings?.menuTitle || 'PROFESSION DEVELOPMENT';
        document.getElementById('menu-subtitle').textContent = snapshot?.settings?.menuSubtitle || 'NODE7 SKILLS';
        document.getElementById('view-eyebrow').textContent = meta[0];
        document.getElementById('view-title').textContent = meta[1];
        document.getElementById('menu-job').textContent = String(snapshot?.currentJob?.label || 'NO JOB').toUpperCase();
        document.getElementById('sidebar-average').textContent = number(summary.averageLevel, 1).toFixed(1);
        document.getElementById('sidebar-xp').textContent = formatNumber(summary.totalXP);

        menuTabs.querySelectorAll('[data-view]').forEach((button) => {
            button.classList.toggle('active', button.dataset.view === state.activeView);
        });

        if (snapshot) renderView();
        menu.classList.toggle('visible', visible);
        menu.setAttribute('aria-hidden', visible ? 'false' : 'true');
    };

    const render = () => {
        applyPreferences();
        renderHud();
        renderMenu();
    };

    const savePreferences = () => {
        applyPreferences();
        post('saveSettings', state.preferences);
    };

    const closeMenu = () => post('close');

    menuTabs.addEventListener('click', (event) => {
        const button = event.target.closest('[data-view]');
        if (!button) return;
        state.activeView = button.dataset.view;
        renderMenu();
        content.scrollTop = 0;
    });

    closeButton.addEventListener('click', closeMenu);
    refreshButton.addEventListener('click', () => post('refresh'));

    content.addEventListener('click', (event) => {
        const skillButton = event.target.closest('[data-skill-select]');
        if (skillButton) {
            state.selectedSkill = skillButton.dataset.skillSelect;
            if (state.activeView === 'overview') state.activeView = 'skills';
            renderMenu();
            return;
        }

        const categoryButton = event.target.closest('[data-category]');
        if (categoryButton) {
            state.category = categoryButton.dataset.category;
            renderMenu();
            return;
        }

        if (event.target.closest('[data-reset-settings]')) {
            const defaults = state.snapshot?.settings?.preferences || {};
            state.preferences = {
                hudEnabled: defaults.HudEnabled !== false,
                hudScale: number(defaults.HudScale, 1),
                hudOpacity: number(defaults.HudOpacity, 0.9),
                compactHud: defaults.CompactHud === true,
                reducedMotion: defaults.ReducedMotion === true
            };
            savePreferences();
            renderMenu();
        }
    });

    content.addEventListener('input', (event) => {
        const input = event.target.closest('[data-setting]');
        if (!input || input.type !== 'range') return;
        state.preferences[input.dataset.setting] = number(input.value);
        const value = input.parentElement.querySelector('.range-value');
        if (value) value.textContent = `${Math.round(number(input.value) * 100)}${input.dataset.suffix || ''}`;
        applyPreferences();
    });

    content.addEventListener('change', (event) => {
        const input = event.target.closest('[data-setting]');
        if (!input) return;
        state.preferences[input.dataset.setting] = input.type === 'checkbox' ? input.checked : number(input.value);
        savePreferences();
    });

    const focusables = () => Array.from(menu.querySelectorAll('button:not([disabled]), input:not([disabled]), [data-nav]'))
        .filter((element, index, list) => list.indexOf(element) === index && element.offsetParent !== null);

    const markFocus = (element) => {
        menu.querySelectorAll('.controller-focus').forEach((item) => item.classList.remove('controller-focus'));
        if (element) {
            element.classList.add('controller-focus');
            element.focus({ preventScroll: false });
        }
    };

    const navigate = (direction) => {
        const items = focusables();
        if (!items.length) return;
        let current = document.activeElement;
        if (!items.includes(current)) {
            markFocus(items[0]);
            return;
        }

        if (direction === 'activate') {
            current.click();
            return;
        }

        if (current.matches('input[type="range"]') && (direction === 'left' || direction === 'right')) {
            const step = number(current.step, 0.05);
            const next = clamp(number(current.value) + (direction === 'right' ? step : -step), number(current.min), number(current.max));
            current.value = String(next);
            current.dispatchEvent(new Event('input', { bubbles: true }));
            current.dispatchEvent(new Event('change', { bubbles: true }));
            return;
        }

        const rect = current.getBoundingClientRect();
        const center = { x: rect.left + rect.width / 2, y: rect.top + rect.height / 2 };
        let best = null;
        let bestScore = Infinity;

        items.forEach((candidate) => {
            if (candidate === current) return;
            const candidateRect = candidate.getBoundingClientRect();
            const candidateCenter = { x: candidateRect.left + candidateRect.width / 2, y: candidateRect.top + candidateRect.height / 2 };
            const dx = candidateCenter.x - center.x;
            const dy = candidateCenter.y - center.y;
            if (direction === 'up' && dy >= -2) return;
            if (direction === 'down' && dy <= 2) return;
            if (direction === 'left' && dx >= -2) return;
            if (direction === 'right' && dx <= 2) return;

            const primary = direction === 'up' || direction === 'down' ? Math.abs(dy) : Math.abs(dx);
            const secondary = direction === 'up' || direction === 'down' ? Math.abs(dx) : Math.abs(dy);
            const score = primary + secondary * 2.4;
            if (score < bestScore) {
                bestScore = score;
                best = candidate;
            }
        });
        if (best) markFocus(best);
    };

    document.addEventListener('keydown', (event) => {
        if (!state.menuOpen) return;
        if (event.key === 'Escape') {
            event.preventDefault();
            closeMenu();
            return;
        }
        if (['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight'].includes(event.key) && !event.target.matches('input[type="range"]')) {
            event.preventDefault();
            navigate(event.key.replace('Arrow', '').toLowerCase());
        }
    });

    window.addEventListener('message', (event) => {
        const data = event.data || {};
        switch (data.action) {
            case 'skills:sync':
                state.snapshot = data.snapshot || null;
                state.change = data.change || null;
                if (data.preferences) state.preferences = { ...state.preferences, ...data.preferences };
                if (!state.selectedSkill) state.selectedSkill = state.snapshot?.primarySkill || skills()[0]?.name || null;
                render();
                break;

            case 'skills:state': {
                const wasOpen = state.menuOpen;
                state.menuOpen = data.menuOpen === true;
                state.hudVisible = data.hudVisible === true;
                state.preview = data.preview === true;
                state.previewSkill = data.previewSkill || null;
                state.paused = data.paused === true;
                if (data.preferences) state.preferences = { ...state.preferences, ...data.preferences };
                render();
                if (!wasOpen && state.menuOpen) setTimeout(() => markFocus(focusables()[0]), 30);
                break;
            }

            case 'skills:pause':
                state.paused = data.paused === true;
                render();
                break;

            case 'skills:navigate':
                if (state.menuOpen) navigate(data.direction);
                break;

            case 'skills:clear':
                state.snapshot = null;
                state.change = null;
                state.menuOpen = false;
                state.hudVisible = false;
                state.preview = false;
                state.previewSkill = null;
                render();
                break;

            default:
                break;
        }
    });

    render();
    post('ready');
})();
