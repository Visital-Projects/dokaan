import { createSlice, PayloadAction } from "@reduxjs/toolkit";
import { Address } from "@/types/ApiResponse";

export interface CheckoutState {
  selectedAddress: Address | null;
  orderNote: string;
  useWallet: boolean;
  rushDelivery: boolean;
  promoCode: string;
  attachments: Record<string, any>;
}

const initialState: CheckoutState = {
  selectedAddress: null,
  orderNote: "",
  useWallet: false,
  rushDelivery: false,
  promoCode: "",
  attachments: {},
};

const checkoutSlice = createSlice({
  name: "checkout",
  initialState,
  reducers: {
    setSelectedAddress: (state, action: PayloadAction<Address | null>) => {
      state.selectedAddress = action.payload;
    },
    setOrderNote: (state, action: PayloadAction<string>) => {
      state.orderNote = action.payload;
    },
    setUseWallet: (state, action: PayloadAction<boolean>) => {
      state.useWallet = action.payload;
    },
    setRusDelivery: (state, action: PayloadAction<boolean>) => {
      state.rushDelivery = action.payload;
    },
    setPromoCode: (state, action: PayloadAction<string>) => {
      state.promoCode = action.payload;
    },
    setCartAttachments: (
      state,
      action: PayloadAction<Record<string, any> | { key: string; value: any }>
    ) => {
      if (
        action.payload &&
        "key" in action.payload &&
        "value" in action.payload &&
        typeof action.payload.key === "string"
      ) {
        state.attachments[action.payload.key] = action.payload.value;
      } else if (action.payload && typeof action.payload === "object") {
        state.attachments = {
          ...state.attachments,
          ...action.payload,
        };
      }
    },
    clearCartAttachments: (state) => {
      state.attachments = {};
    },
  },
});

export const {
  setSelectedAddress,
  setOrderNote,
  setUseWallet,
  setRusDelivery,
  setPromoCode,
  setCartAttachments,
  clearCartAttachments,
} = checkoutSlice.actions;
export default checkoutSlice.reducer;
