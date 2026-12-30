.pragma library

function normalized(value) {
    return String(value ?? "").trim().toLowerCase();
}

function appRecord(entry) {
    return {
        entry: entry,
        id: normalized(entry.id).replace(/\.desktop$/, ""),
        name: normalized(entry.name),
        genericName: normalized(entry.genericName),
        executable: (entry.command?.[0] ?? "").split("/").pop(),
        startupClass: normalized(entry.startupClass),
        icon: entry.icon ?? ""
    };
}

function isRelated(parent, child) {
    if (!parent.id || parent.id === child.id || !child.id.startsWith(parent.id))
        return false;

    const idHasBoundary = /^[-_.]/.test(child.id.slice(parent.id.length));
    const sameStartupClass = parent.startupClass && parent.startupClass === child.startupClass;
    const sameGenericName = parent.genericName && parent.genericName === child.genericName;
    const extendsName = child.name.startsWith(parent.name + " ");
    const extendsExecutable = parent.executable && child.executable.startsWith(parent.executable);

    if (idHasBoundary) {
        const relatedExecutable = extendsExecutable && (child.executable === parent.executable ||
            /^[-_.]/.test(child.executable.slice(parent.executable.length)));
        return relatedExecutable || sameStartupClass || (extendsName && sameGenericName);
    }

    return extendsName && sameGenericName && (extendsExecutable || sameStartupClass);
}

function buildFamilies(entries) {
    const records = entries.filter(entry => entry && !entry.noDisplay && entry.name).map(appRecord);
    const byIcon = new Map();
    for (const record of records) {
        if (!record.icon)
            continue;
        if (!byIcon.has(record.icon))
            byIcon.set(record.icon, []);
        byIcon.get(record.icon).push(record);
    }

    const parents = new Map();
    for (const group of byIcon.values()) {
        for (const child of group) {
            let parent = null;
            for (const candidate of group) {
                if (isRelated(candidate, child) && (!parent || candidate.id.length < parent.id.length))
                    parent = candidate;
            }
            if (parent)
                parents.set(child, parent);
        }
    }

    const families = new Map();
    for (const record of records) {
        let parent = record;
        while (parents.has(parent))
            parent = parents.get(parent);
        if (!families.has(parent))
            families.set(parent, { parent: parent, children: [] });
        if (parent !== record)
            families.get(parent).children.push(record);
    }
    return Array.from(families.values());
}

function rank(record, query) {
    if (!query || record.name === query)
        return 0;
    if (record.name.startsWith(query))
        return 1;
    if (record.name.includes(query))
        return 2;

    const entry = record.entry;
    const metadata = [record.genericName, entry.comment, (entry.categories ?? []).join(" "), (entry.keywords ?? []).join(" ")];
    return metadata.some(field => normalized(field).includes(query)) ? 3 : Infinity;
}

function usageCount(entry, counts) {
    const count = counts[entry.id];
    return Number.isSafeInteger(count) && count > 0 ? count : 0;
}

function result(record, score, familyId, variation, variantCount, expanded, usage = 0) {
    const entry = record.entry;
    return {
        desktopEntry: entry,
        name: entry.name,
        genericName: entry.genericName,
        comment: entry.comment,
        icon: entry.icon,
        appId: record.id,
        rank: score,
        usage: usage,
        familyId: familyId,
        variant: variation,
        variantCount: variantCount,
        expanded: expanded
    };
}

function compare(left, right) {
    return left.rank - right.rank || right.usage - left.usage ||
        left.name.localeCompare(right.name) || left.appId.localeCompare(right.appId);
}

function results(families, text, expandedFamily, counts = {}) {
    const query = normalized(text);
    const matches = [];
    for (const family of families) {
        const parent = family.parent;
        const parentRank = rank(parent, query);
        const variants = [];
        let familyUsage = query ? 0 : usageCount(parent.entry, counts);
        for (const child of family.children) {
            const childRank = rank(child, query);
            const childUsage = query ? 0 : usageCount(child.entry, counts);
            familyUsage += childUsage;
            if (childRank < parentRank)
                matches.push({ row: result(child, childRank, "", false, 0, false), children: [] });
            else
                variants.push(result(child, childRank, parent.id, true, 0, false, childUsage));
        }
        if (Number.isFinite(parentRank)) {
            const expanded = expandedFamily === parent.id && variants.length > 0;
            matches.push({
                row: result(parent, parentRank, parent.id, false, variants.length, expanded, familyUsage),
                children: expanded ? variants.sort(compare) : []
            });
        }
    }

    const rows = [];
    for (const match of matches.sort((left, right) => compare(left.row, right.row)))
        rows.push(match.row, ...match.children);
    return rows;
}
