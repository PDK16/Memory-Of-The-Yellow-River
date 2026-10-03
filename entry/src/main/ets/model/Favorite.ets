import { Site } from './Site';

export interface Favorite {
  id: number;
  siteId: number;
  userId: string;
  createdAt: number;
  updatedAt: number;
}

export interface FavoriteWithSite {
  favorite: Favorite;
  site: Site;
}
