import { useState, FC } from "react";
import {
  Modal,
  ModalBody,
  ModalContent,
  ModalHeader,
  useDisclosure,
} from "@heroui/react";
import { TruckElectric } from "lucide-react";
import GoogleLoginBtn from "../Functional/GoogleLoginBtn";

export const RegisterModal: FC = () => {
  const { isOpen, onOpen, onOpenChange } = useDisclosure();
  const [isLoading, setIsLoading] = useState(false);

  return (
    <>
      {/* Trigger Button */}
      <button
        id="register-btn"
        className="hidden"
        onClick={onOpen}
      />

      <Modal
        isOpen={isOpen}
        onOpenChange={onOpenChange}
        placement="center"
        scrollBehavior="inside"
        backdrop="blur"
        size="md"
        classNames={{
          base: "rounded-lg",
          header: "border-b border-divider",
          footer: "border-t border-divider",
        }}
      >
        <ModalContent>
          {() => (
            <>
              <ModalHeader className="flex flex-col gap-1">
                <div className="flex items-center gap-2">
                  <TruckElectric className="text-primary" size={24} />
                  <h2 className="font-semibold">
                    Create Account
                  </h2>
                </div>
                <p className="text-sm text-default-500">
                  Create your Dokaan account using Google.
                </p>
              </ModalHeader>

              <ModalBody className="py-6 flex flex-col items-center justify-center">
                <div className="w-full py-4 flex justify-center">
                  <GoogleLoginBtn
                    isLoading={isLoading}
                    onOpenChange={onOpenChange}
                    setIsLoading={setIsLoading}
                    context="register"
                  />
                </div>
              </ModalBody>
            </>
          )}
        </ModalContent>
      </Modal>
    </>
  );
};

export default RegisterModal;
