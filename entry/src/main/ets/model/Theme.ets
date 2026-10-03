export interface Theme {
  id: number;
  name: string;
  desc: string;
  createdAt: number;
}

export interface ThemeNode {
  id: number;
  name: string;
  count: number;
}

export interface ThemeEdge {
  themeId: number;
  siteId: number;
}

export interface ThemeGraph {
  themes: ThemeNode[];
  edges: ThemeEdge[];
}
