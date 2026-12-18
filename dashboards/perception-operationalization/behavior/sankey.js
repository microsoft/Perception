  function svgElement(tag, attributes, text) {
    const value = document.createElementNS('http://www.w3.org/2000/svg', tag);
    Object.entries(attributes || {}).forEach(function (entry) {
      value.setAttribute(entry[0], entry[1]);
    });
    if (text !== undefined) value.textContent = text;
    return value;
  }

  export function renderSankey(svg, report, openConversation) {
    svg.replaceChildren();
    const content = report.analysisScope === 'saved-content';
    const review = report.analysisScope === 'agent-review';
    const statuses = review ? ['insufficient-evidence', 'no-deviation-observed', 'potential-deviation'] : content ? ['not-assessed'] : ['baseline-building', 'expected', 'review', 'high-deviation'];
    const statusLabels = {
      'insufficient-evidence': 'Insufficient / not reviewed',
      'no-deviation-observed': 'No deviation in reviewed excerpts',
      'potential-deviation': 'Potential report deviation',
      'not-assessed': 'Content only / no baseline',
      'baseline-building': 'Baseline building',
      expected: 'Expected',
      review: 'Review',
      'high-deviation': 'High deviation'
    };
    const statusColors = {
      'insufficient-evidence': '#7a8798',
      'no-deviation-observed': '#237a43',
      'potential-deviation': '#d18a16',
      'no-signal': '#237a43',
      'not-assessed': '#7a8798',
      'baseline-building': '#7a8798',
      expected: '#237a43',
      review: '#d18a16',
      'high-deviation': '#ad3434'
    };
    const agentColors = ['#356fa8', '#6f5aa8', '#23858c', '#9b6b2f', '#3e7f52', '#8b4f77', '#536b8f'];
    const agentNames = report.agents.map(function (item) { return item.agent; });
    const records = report.runs.map(function (run) {
      const analysis = run.analysis || {};
      return {
        run: run,
        agent: run.agent,
        executionStatus: analysis.executionStatus,
        theme: (analysis.themeTags || [])[0] || analysis.topicTheme || 'Unclassified',
        status: analysis.driftStatus || 'baseline-building'
      };
    });
    if (!records.length) return;

    const agentNodes = agentNames.map(function (name, index) {
      return { key: name, label: shortAgentName(name), value: records.filter(function (item) { return item.agent === name; }).length, color: agentColors[index % agentColors.length] };
    });
    function themeKey(record) {
      return review ? record.theme : record.agent + '\u241f' + record.theme;
    }
    const themeMap = new Map();
    records.forEach(function (item) {
      const key = themeKey(item);
      if (!themeMap.has(key)) themeMap.set(key, { key: key, agent: item.agent, label: item.theme, value: 0, color: review ? statusColors[item.executionStatus] : agentColors[agentNames.indexOf(item.agent) % agentColors.length] });
      themeMap.get(key).value += 1;
    });
    const themeNodes = Array.from(themeMap.values()).sort(function (left, right) {
      return (review ? 0 : agentNames.indexOf(left.agent) - agentNames.indexOf(right.agent)) || right.value - left.value || left.label.localeCompare(right.label);
    });
    const statusNodes = statuses.map(function (status) {
      return { key: status, label: statusLabels[status], value: records.filter(function (item) { return item.status === status; }).length, color: statusColors[status] };
    });

    const width = review ? 1480 : 1280;
    const top = 42;
    const bottom = 24;
    const height = Math.max(720, (themeNodes.length * 24) + top + bottom);
    const available = height - top - bottom;
    const paddings = { agents: 18, themes: review ? 28 : 7, statuses: 28 };
    const scale = Math.min(
      (available - (paddings.agents * (agentNodes.length - 1))) / records.length,
      (available - (paddings.themes * (themeNodes.length - 1))) / records.length,
      (available - (paddings.statuses * (statusNodes.length - 1))) / records.length
    );
    function layout(nodes, x, padding) {
      const total = nodes.reduce(function (sum, node) { return sum + (node.value * scale); }, 0) + (padding * (nodes.length - 1));
      let y = top + ((available - total) / 2);
      nodes.forEach(function (node) {
        node.x0 = x;
        node.x1 = x + 16;
        node.y0 = y;
        node.y1 = y + (node.value * scale);
        node.inOffset = 0;
        node.outOffset = 0;
        y = node.y1 + padding;
      });
    }
    const agentX = review ? 310 : 185;
    layout(agentNodes, agentX, paddings.agents);
    layout(themeNodes, 650, paddings.themes);
    layout(statusNodes, 1085, paddings.statuses);
    const agentByKey = new Map(agentNodes.map(function (node) { return [node.key, node]; }));
    const themeByKey = new Map(themeNodes.map(function (node) { return [node.key, node]; }));
    const statusByKey = new Map(statusNodes.map(function (node) { return [node.key, node]; }));

    function aggregateLinks(sourceKey, targetKey) {
      const links = new Map();
      records.forEach(function (record) {
        const source = sourceKey(record);
        const target = targetKey(record);
        const key = source + '\u241f' + target;
        if (!links.has(key)) links.set(key, { sourceKey: source, targetKey: target, value: 0, runs: [] });
        const link = links.get(key);
        link.value += 1;
        link.runs.push(record.run);
      });
      return Array.from(links.values());
    }
    const leftLinks = aggregateLinks(
      function (record) { return record.agent; },
      themeKey
    );
    const rightLinks = aggregateLinks(
      themeKey,
      function (record) { return record.status; }
    );
    leftLinks.sort(function (left, right) { return themeByKey.get(left.targetKey).y0 - themeByKey.get(right.targetKey).y0; });
    rightLinks.sort(function (left, right) {
      const leftOutlier = left.targetKey === 'review' || left.targetKey === 'high-deviation' ? 1 : 0;
      const rightOutlier = right.targetKey === 'review' || right.targetKey === 'high-deviation' ? 1 : 0;
      return leftOutlier - rightOutlier ||
        statusByKey.get(left.targetKey).y0 - statusByKey.get(right.targetKey).y0 ||
        themeByKey.get(left.sourceKey).y0 - themeByKey.get(right.sourceKey).y0;
    });

    svg.setAttribute('viewBox', '0 0 ' + width + ' ' + height);
    svg.append(svgElement('text', { x: agentX, y: 20, class: 'column-label' }, content ? 'Saved sources' : 'Agents'));
    svg.append(svgElement('text', { x: 650, y: 20, class: 'column-label' }, review ? 'Execution check' : content ? 'Content topics' : 'Conversation themes'));
    svg.append(svgElement('text', { x: 1085, y: 20, class: 'column-label' }, review ? 'Session report assessment' : content ? 'Analysis scope' : 'Outcome / outliers'));

    function drawLinks(links, sourceMap, targetMap, colorFor, outlierFor) {
      links.forEach(function (link) {
        const source = sourceMap.get(link.sourceKey);
        const target = targetMap.get(link.targetKey);
        const thickness = Math.max(1.5, link.value * scale);
        const sy = source.y0 + source.outOffset + (thickness / 2);
        const ty = target.y0 + target.inOffset + (thickness / 2);
        source.outOffset += thickness;
        target.inOffset += thickness;
        const middle = (source.x1 + target.x0) / 2;
        const path = svgElement('path', {
          d: 'M ' + source.x1 + ' ' + sy + ' C ' + middle + ' ' + sy + ', ' + middle + ' ' + ty + ', ' + target.x0 + ' ' + ty,
          stroke: colorFor(link, source, target),
          'stroke-width': thickness,
          class: 'flow' + (outlierFor(link) ? ' outlier' : ''),
          tabindex: '0',
          role: 'button'
        });
        path.append(svgElement('title', {}, source.label + ' \u2192 ' + target.label + ': ' + link.value + (review ? ' agent run' : content ? ' content record' : ' conversation') + (link.value === 1 ? '' : 's')));
        function activate() { if (link.runs.length) openConversation(link.runs[0]); }
        path.addEventListener('click', activate);
        path.addEventListener('keydown', function (event) {
          if (event.key === 'Enter' || event.key === ' ') {
            event.preventDefault();
            activate();
          }
        });
        svg.append(path);
      });
    }
    drawLinks(leftLinks, agentByKey, themeByKey, function (link, source) { return source.color; }, function () { return false; });
    themeNodes.forEach(function (node) { node.outOffset = 0; });
    statusNodes.forEach(function (node) { node.inOffset = 0; });
    drawLinks(rightLinks, themeByKey, statusByKey, function (link, source, target) { return target.color; }, function (link) { return link.targetKey === 'potential-deviation' || link.targetKey === 'review' || link.targetKey === 'high-deviation'; });

    function drawNodes(nodes, labelSide, strong) {
      nodes.forEach(function (node) {
        svg.append(svgElement('rect', { x: node.x0, y: node.y0, width: node.x1 - node.x0, height: Math.max(2, node.y1 - node.y0), fill: node.color, class: 'node' }));
        const label = node.label.length > 42 ? node.label.slice(0, 39) + '\u2026' : node.label;
        const x = labelSide === 'left' ? node.x0 - 8 : node.x1 + 8;
        svg.append(svgElement('text', { x: x, y: ((node.y0 + node.y1) / 2) + 3, 'text-anchor': labelSide === 'left' ? 'end' : 'start', class: 'node-label' + (strong ? ' strong' : '') }, label + ' (' + node.value + ')'));
      });
    }
    drawNodes(agentNodes, 'left', true);
    drawNodes(themeNodes, 'right', false);
    drawNodes(statusNodes, 'right', true);
  }

  function shortAgentName(name) {
    return String(name || 'Unknown agent')
      .replace(/^Global\.Microsoft\.Defender\./, '')
      .replace(/Agent$/, '')
      .replace(/([a-z])([A-Z])/g, '$1 $2');
  }
