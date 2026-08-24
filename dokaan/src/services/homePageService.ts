import {
  getBannerImages,
  getBrands,
  getCategories,
  getProducts,
  getSections,
  getSettings,
  getStores,
  getSubCategories,
} from "@/routes/api";
import {
  Banner,
  Brand,
  Category,
  FeaturedSection,
  Product,
  Settings,
  Store,
} from "@/types/ApiResponse";

export type HomePageData = {
  settings: Settings;
  categories: Category[];
  banners: {
    top: Banner[];
    carousel: Banner[];
    [key: string]: Banner[];
  };
  products: Product[];
  brands: Brand[];
  stores: Store[];
  sections: FeaturedSection[];
};

type HomePageParams = {
  lat?: string;
  lng?: string;
  access_token?: string;
  homeCategory?: string;
};

export const getHomePageData = async (
  params: HomePageParams = {},
): Promise<HomePageData> => {
  const { lat = "", lng = "", access_token = "", homeCategory = "" } = params;

  let settings: Settings = {} as Settings;
  let categories: Category[] = [];
  let banners: { top: Banner[]; carousel: Banner[] } = {
    top: [],
    carousel: [],
  };
  let products: Product[] = [];
  let brands: Brand[] = [];
  let stores: Store[] = [];
  let sections: FeaturedSection[] = [];

  try {
    const settingsResponse = await getSettings();
    if (settingsResponse.success && settingsResponse.data) {
      settings = settingsResponse.data;
    }
  } catch (error) {
    console.error("Failed to fetch settings:", error);
  }

  try {
    const isAllCategory = homeCategory === "all";
    const slug = isAllCategory || !homeCategory ? undefined : homeCategory;

    const categoriesResponse = await (isAllCategory
      ? getSubCategories({
          slug,
          latitude: lat || undefined,
          longitude: lng || undefined,
          filter: "top_category",
        })
      : getCategories({
          slug,
          latitude: lat || undefined,
          longitude: lng || undefined,
        }));

    if (categoriesResponse.success && categoriesResponse.data) {
      categories = categoriesResponse.data.data || [];
    }
  } catch (error) {
    console.error("Failed to fetch categories:", error);
  }

  try {
    const bannersResponse = await getBannerImages({
      scope_category_slug: homeCategory || undefined,
      per_page: 50,
      latitude: lat || undefined,
      longitude: lng || undefined,
    });

    if (bannersResponse.success && bannersResponse.data) {
      const allBanners = bannersResponse.data.data || {};
      banners = {
        top: allBanners.top || [],
        carousel: allBanners.carousel || [],
      };
    }
  } catch (error) {
    console.error("Failed to fetch banners:", error);
  }

  try {
    const brandsResponse = await getBrands({
      scope_category_slug: homeCategory || undefined,
      latitude: lat || undefined,
      longitude: lng || undefined,
    });

    if (brandsResponse.success && brandsResponse.data) {
      brands = brandsResponse.data.data || [];
    }
  } catch (error) {
    console.error("Failed to fetch brands:", error);
  }

  if (lat && lng) {
    try {
      const productsResponse = await getProducts({
        latitude: lat,
        longitude: lng,
        access_token,
        include_child_categories: 0,
        categories: homeCategory
          ? homeCategory == "all"
            ? undefined
            : homeCategory
          : undefined,
      });

      if (productsResponse.success && productsResponse.data) {
        products = productsResponse.data.data || [];
      }
    } catch (error) {
      console.error("Failed to fetch products:", error);
    }
  }

  try {
    const storesResponse = await getStores({
      latitude: lat || undefined,
      longitude: lng || undefined,
    });

    if (storesResponse.success && storesResponse.data) {
      stores = storesResponse.data.data || [];
    }
  } catch (error) {
    console.error("Failed to fetch stores:", error);
  }

  try {
    const sectionsResponse = await getSections({
      latitude: lat || undefined,
      longitude: lng || undefined,
      access_token,
      scope_category_slug: homeCategory || undefined,
    });

    if (sectionsResponse.success && sectionsResponse.data) {
      sections = sectionsResponse.data.data || [];
    }
  } catch (error) {
    console.error("Failed to fetch sections:", error);
  }

  return {
    settings,
    categories,
    banners,
    products,
    brands,
    stores,
    sections,
  };
};
