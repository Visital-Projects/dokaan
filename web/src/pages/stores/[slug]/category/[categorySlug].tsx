import { GetServerSideProps } from "next";
import { getProducts, getSettings, getSpecificStore, getSidebarFilters } from "@/routes/api";
import React, {
  useState,
  useEffect,
  useCallback,
  useMemo,
  useRef,
} from "react";
import { isSSR } from "@/helpers/getters";
import MyBreadcrumbs from "@/components/custom/MyBreadcrumbs";
import PageHeader from "@/components/custom/PageHeader";
import ProductCard from "@/components/Cards/ProductCard";
import ProductCardSkeleton from "@/components/Skeletons/ProductCardSkeleton";
import StoreProfileSkeleton from "@/components/Skeletons/StoreProfileSkeleton";
import InfiniteScroll from "@/components/Functional/InfiniteScroll";
import { useInfiniteData } from "@/hooks/useInfiniteData";
import ProductFilter from "@/components/Products/ProductFilter";
import { Product, PaginatedResponse, Store, Category } from "@/types/ApiResponse";
import { NextPageWithLayout } from "@/types";
import { getAccessTokenFromContext } from "@/helpers/auth";
import InfiniteScrollStatus from "@/components/Functional/InfiniteScrollStatus";
import { useRouter } from "next/router";
import { formatString } from "@/helpers/validator";
import NoProductsFound from "@/components/NoProductsFound";
import { ArrowRight, ShoppingCart } from "lucide-react";
import { loadTranslations } from "@/../i18n";
import DynamicSEO from "@/SEO/DynamicSEO";
import {
  generateBreadcrumbSchema,
  generateMetaDescription,
} from "@/helpers/seo";
import { useTranslation } from "react-i18next";
import { Button } from "@heroui/react";
import { getUserLocationFromContext } from "@/helpers/functionalHelpers";
import StoreProfile from "@/components/StoreProfile";
import useSWR from "swr";
import { trackStoreView } from "@/lib/analytics";
import {
  SelectedFilters,
  SortOption,
} from "@/components/Products/ProductFilter";
import { useSettings } from "@/contexts/SettingsContext";
import { getCookie } from "@/lib/cookies";
import { UserLocation } from "@/components/Location/types/LocationAutoComplete.types";

interface CategoryProductsPageProps {
  initialProducts: PaginatedResponse<Product[]> | null;
  initialFilters?: SelectedFilters;
  error?: string;
  storeSlug: string;
  categorySlug: string;
  initialStore: Store | null;
  initialStoreCategories?: Category[];
}

const PER_PAGE = 24;

const parseFiltersFromQuery = (query: {
  [key: string]: string | string[] | undefined;
}): SelectedFilters => {
  const parseQueryParam = (param: string | string[] | undefined): string[] => {
    if (!param) return [];
    if (Array.isArray(param)) return param;
    return param.split(",");
  };

  const parseSingleParam = (param: string | string[] | undefined): string => {
    if (!param) return "";
    if (Array.isArray(param)) return param[0] || "";
    return param;
  };

  return {
    categories: parseQueryParam(query.categories),
    brands: parseQueryParam(query.brands),
    colors: parseQueryParam(query.colors),
    attribute_values: parseQueryParam(query.attribute_values),
    sort: query.sort ? (query.sort as SortOption) : "relevance",
    search: parseSingleParam(query.search),
  };
};

const filtersToQueryParams = (
  filters: SelectedFilters,
): Record<string, string> => {
  const params: Record<string, string> = {};

  if (filters.categories.length > 0) {
    params.categories = filters.categories.join(",");
  }
  if (filters.brands.length > 0) {
    params.brands = filters.brands.join(",");
  }
  if (filters.colors.length > 0) {
    params.colors = filters.colors.join(",");
  }
  if (filters.attribute_values.length > 0) {
    params.attribute_values = filters.attribute_values.join(",");
  }
  if (filters.sort) {
    params.sort = filters.sort;
  }
  if (filters.search && filters.search.trim() !== "") {
    params.search = filters.search.trim();
  }

  return params;
};

const CategoryProductsPage: NextPageWithLayout<CategoryProductsPageProps> = ({
  initialProducts,
  initialFilters,
  storeSlug,
  categorySlug,
  initialStore,
  initialStoreCategories = [],
}) => {
  const router = useRouter();
  const { t } = useTranslation();
  const { isSingleVendor } = useSettings();
  const slug = storeSlug || (router.query.slug as string);
  const currentCategorySlug = categorySlug || (router.query.categorySlug as string);

  const computedInitialFilters = useMemo(() => {
    const filters = initialFilters || (router.isReady ? parseFiltersFromQuery(router.query) : {
      categories: [],
      brands: [],
      colors: [],
      attribute_values: [],
      sort: "relevance" as SortOption,
      search: "",
    });
    if (currentCategorySlug && currentCategorySlug !== "all") {
      filters.categories = [currentCategorySlug];
    } else {
      filters.categories = [];
    }
    return filters;
  }, [initialFilters, router.isReady, router.query, currentCategorySlug]);

  const [selectedFilters, setSelectedFilters] = useState<SelectedFilters>(
    computedInitialFilters,
  );
  const isInternalRouteUpdate = useRef(false);

  const { data: storeData, isLoading: isStoreLoading } = useSWR<
    Store | undefined
  >(
    `/stores/${slug}`,
    async () => {
      if (!slug) return undefined;
      const res = await getSpecificStore(slug);
      return res.data || undefined;
    },
    {
      revalidateOnFocus: false,
      revalidateOnReconnect: false,
      revalidateOnMount: !isSSR(),
    },
  );

  const store = initialStore || storeData;

  const { data: sidebarFiltersData } = useSWR(
    store ? `/stores/${slug}/filters` : null,
    async () => {
      const { lat = "", lng = "" } =
        (getCookie("userLocation") as UserLocation) || {};
      const res = await getSidebarFilters({
        latitude: lat,
        longitude: lng,
        categories: "",
        brands: "",
        attribute_values: "",
        type: "store",
        value: slug,
      });
      return res.success && res.data ? res.data : null;
    },
    {
      revalidateOnFocus: false,
      revalidateOnReconnect: false,
    }
  );

  const categoriesList = useMemo(() => {
    return sidebarFiltersData?.categories || initialStoreCategories || [];
  }, [sidebarFiltersData, initialStoreCategories]);

  useEffect(() => {
    if (store) {
      trackStoreView(store.slug, store.name);
    }
  }, [store]);

  const currentCategory = useMemo(() => {
    return categoriesList.find((c) => c.slug === currentCategorySlug);
  }, [categoriesList, currentCategorySlug]);

  const categoryName = useMemo(() => {
    if (currentCategorySlug === "all") return t("all") || "All";
    return currentCategory?.title || formatString(currentCategorySlug || "");
  }, [currentCategory, currentCategorySlug, t]);

  const {
    data: products,
    isLoading,
    isLoadingMore,
    hasMore,
    total,
    loadMore,
    refetch,
  } = useInfiniteData<Product>({
    fetcher: (params) => getProducts({ ...params, store: slug }),
    perPage: PER_PAGE,
    initialData: initialProducts?.data?.data || [],
    initialTotal: initialProducts?.data?.total || 0,
    passLocation: false,
    dataKey: `/stores/${slug}/category/${currentCategorySlug}`,
    extraParams: {
      categories:
        currentCategorySlug !== "all"
          ? currentCategorySlug
          : undefined,
      brands:
        selectedFilters?.brands?.length > 0
          ? selectedFilters.brands.join(",")
          : undefined,
      colors:
        selectedFilters?.colors?.length > 0
          ? selectedFilters.colors.join(",")
          : undefined,
      attribute_values:
        selectedFilters?.attribute_values?.length > 0
          ? selectedFilters.attribute_values.join(",")
          : undefined,
      sort: selectedFilters?.sort ? selectedFilters.sort : undefined,
      search:
        typeof selectedFilters?.search === "string" &&
        selectedFilters.search.trim() !== ""
          ? selectedFilters.search.trim()
          : undefined,
      include_child_categories: 0,
    },
  });

  const updateURL = useCallback(
    async (filters: SelectedFilters) => {
      const queryParams = filtersToQueryParams(filters);
      delete queryParams.categories;

      const filteredParams = Object.fromEntries(
        Object.entries(queryParams).filter(([, value]) => value),
      );

      const preservedQuery = Object.fromEntries(
        Object.entries(router.query || {}).filter(
          ([key]) =>
            ![
              "categories",
              "brands",
              "colors",
              "sort",
              "search",
              "attribute_values",
              "slug",
              "categorySlug",
            ].includes(key),
        ),
      );

      await router.push(
        {
          pathname: router.pathname,
          query: {
            ...preservedQuery,
            slug,
            categorySlug: currentCategorySlug,
            ...filteredParams,
          },
        },
        undefined,
        { shallow: true },
      );
    },
    [router, slug, currentCategorySlug],
  );

  const onApplyFilters = useCallback(
    async (filters: SelectedFilters) => {
      setSelectedFilters(filters);
      isInternalRouteUpdate.current = true;
      try {
        await updateURL(filters);
      } finally {
        isInternalRouteUpdate.current = false;
      }
    },
    [updateURL],
  );

  useEffect(() => {
    const handleRouteChange = () => {
      if (isInternalRouteUpdate.current) return;
      const newFilters = parseFiltersFromQuery(router.query);
      if (currentCategorySlug && currentCategorySlug !== "all") {
        newFilters.categories = [currentCategorySlug];
      }
      setSelectedFilters((prev) => {
        if (JSON.stringify(prev) === JSON.stringify(newFilters)) return prev;
        return newFilters;
      });
    };

    router.events.on("routeChangeComplete", handleRouteChange);
    return () => {
      router.events.off("routeChangeComplete", handleRouteChange);
    };
  }, [router.events, router.query, currentCategorySlug]);

  useEffect(() => {
    if (isSingleVendor) {
      router.replace("/");
    }
  }, [isSingleVendor, router]);

  if (isSingleVendor) return null;

  const breadcrumbSchema = generateBreadcrumbSchema([
    { name: "Home", url: "/" },
    { name: t("pages.storeProductsPage.breadcrumbs.stores"), url: "/stores" },
    { name: store?.name || formatString(slug), url: `/stores/${slug}` },
    { name: categoryName, url: `/stores/${slug}/category/${currentCategorySlug}` },
  ]);

  const seoTitle = store ? `${categoryName} | ${store.name}` : categoryName;
  const metaDescription = store
    ? generateMetaDescription(
        `Browse ${categoryName} from ${store.name}. ${store.description || ""}`,
        160,
      )
    : t("pages.storeProductsPage.subtitle");

  return (
    <>
      <DynamicSEO
        title={seoTitle}
        description={metaDescription}
        keywords={`${categoryName}, ${store?.name || ""}, store, shop, products`}
        canonical={`/stores/${slug}/category/${currentCategorySlug}`}
        ogType="website"
        ogTitle={seoTitle}
        ogDescription={metaDescription}
        ogImage={store?.logo}
        ogImageAlt={seoTitle}
        jsonLd={[breadcrumbSchema].filter(Boolean)}
      />

      <div className="min-h-screen">
        <MyBreadcrumbs
          breadcrumbs={[
            {
              href: "/stores",
              label: t("pages.storeProductsPage.breadcrumbs.stores"),
            },
            { href: `/stores/${slug}`, label: store?.name || formatString(slug) },
            { href: `/stores/${slug}/category/${currentCategorySlug}`, label: categoryName },
          ]}
        />

        <button
          id="refetch-store-products"
          className="hidden"
          onClick={() => {
            refetch();
          }}
        />

        <PageHeader
          title={categoryName}
          subtitle={store?.name || formatString(slug)}
          highlightText={
            total
              ? t("pages.storeProductsPage.highlight", { count: total })
              : ""
          }
        />
        <div className="flex flex-col justify-center items-center gap-8">
          {isStoreLoading && !store ? (
            <StoreProfileSkeleton />
          ) : store ? (
            <StoreProfile store={store} />
          ) : null}

          <div className="flex w-full gap-2 flex-col md:flex-row">
            <div className="flex-none h-full">
              <ProductFilter
                selectedFilters={selectedFilters}
                setSelectedFilters={setSelectedFilters}
                onApplyFilters={onApplyFilters}
                totalProducts={total}
                searchComponent={true}
                sidebarType="store"
                sidebarValue={slug}
                hideCategoryFilter={true}
              />
            </div>

            <div className="flex-1">
              <InfiniteScroll
                hasMore={hasMore}
                isLoading={isLoadingMore}
                onLoadMore={loadMore}
              >
                <div className="grid grid-cols-2 xs:grid-cols-2 sm:grid-cols-4 md:grid-cols-5 lg:grid-cols-6 gap-2">
                  {isLoading && products.length === 0
                    ? Array.from({ length: PER_PAGE }).map((_, i) => (
                        <ProductCardSkeleton key={i} />
                      ))
                    : products.map((product) => (
                        <ProductCard
                          key={product.id}
                          product={product}
                          hideStoreName={true}
                        />
                      ))}
                </div>

                {isLoadingMore && (
                  <div className="grid grid-cols-2 xs:grid-cols-2 sm:grid-cols-4 md:grid-cols-5 lg:grid-cols-6 gap-2 mt-6">
                    {Array.from({ length: PER_PAGE }).map((_, i) => (
                      <ProductCardSkeleton key={`loading-${i}`} />
                    ))}
                  </div>
                )}

                {products.length > 0 && !isLoading ? (
                  <InfiniteScrollStatus
                    entityType="product"
                    total={total}
                    hasMore={hasMore}
                  />
                ) : (
                  <NoProductsFound
                    icon={ShoppingCart}
                    title={t("pages.storeProductsPage.noProducts.title")}
                    description={t(
                      "pages.storeProductsPage.noProducts.description",
                    )}
                    customActions={
                      <div className="flex w-full justify-center items-center">
                        <Button
                          color="primary"
                          className="h-8"
                          variant="solid"
                          onPress={() => {
                            router.push(`/stores/${slug}`);
                          }}
                          endContent={<ArrowRight size={16} />}
                        >
                          {t("pages.storeProductsPage.breadcrumbs.stores") || "Back to Store"}
                        </Button>
                      </div>
                    }
                  />
                )}
              </InfiniteScroll>
            </div>
          </div>
        </div>
      </div>
    </>
  );
};

export const getServerSideProps: GetServerSideProps | undefined = isSSR()
  ? async (context) => {
      try {
        const { slug, categorySlug } = context.params || {};
        const access_token = (await getAccessTokenFromContext(context)) || "";
        const { lat = "", lng = "" } =
          (await getUserLocationFromContext(context)) || {};
        await loadTranslations(context);

        if (!slug || Array.isArray(slug) || !categorySlug || Array.isArray(categorySlug)) {
          return {
            notFound: true,
          };
        }

        const initialFilters = parseFiltersFromQuery(context.query);
        if (categorySlug !== "all") {
          initialFilters.categories = [categorySlug];
        }

        const apiParams: any = {
          page: 1,
          per_page: PER_PAGE,
          store: slug,
          latitude: lat,
          longitude: lng,
          access_token,
          include_child_categories: 0,
        };

        if (categorySlug !== "all") {
          apiParams.categories = categorySlug;
        }
        if (initialFilters.brands.length > 0) {
          apiParams.brands = initialFilters.brands.join(",");
        }
        if (initialFilters.colors.length > 0) {
          apiParams.colors = initialFilters.colors.join(",");
        }
        if (initialFilters.attribute_values.length > 0) {
          apiParams.attribute_values =
            initialFilters.attribute_values.join(",");
        }
        if (initialFilters.sort) {
          apiParams.sort = initialFilters.sort;
        }
        if (initialFilters.search) {
          apiParams.search = initialFilters.search;
        }

        const products = await getProducts(apiParams);
        const settings = await getSettings();
        const store = await getSpecificStore(slug);

        let initialStoreCategories: Category[] = [];
        try {
          const sidebarFilters = await getSidebarFilters({
            latitude: lat,
            longitude: lng,
            categories: "",
            brands: "",
            attribute_values: "",
            type: "store",
            value: slug,
            access_token,
          });
          initialStoreCategories = sidebarFilters.success && sidebarFilters.data ? sidebarFilters.data.categories : [];
        } catch (filterErr) {
          console.error("Failed to load initial store categories:", filterErr);
        }

        const systemSettings = settings?.data?.find(
          (s: { variable: string }) => s.variable === "system",
        )?.value as { systemVendorType?: string } | undefined;
        if (systemSettings?.systemVendorType === "single") {
          return { redirect: { destination: "/", permanent: false } };
        }

        return {
          props: {
            initialProducts: products,
            initialFilters,
            initialSettings: settings.data,
            storeSlug: slug,
            categorySlug,
            initialStore: store.data,
            initialStoreCategories,
          },
        };
      } catch (err) {
        console.error("Error in getServerSideProps:", err);
        return {
          props: {
            initialProducts: null,
            initialFilters: {
              categories: [],
              brands: [],
              colors: [],
              attribute_values: [],
              sort: "relevance",
            },
            initialSettings: null,
            initialStore: null,
            storeSlug: "",
            categorySlug: "",
            error:
              err instanceof Error
                ? err.message
                : "An error occurred during SSR",
          },
        };
      }
    }
  : undefined;

export default CategoryProductsPage;
