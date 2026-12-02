package com.ibme.funedu.server.billing;

import java.util.Map;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration(proxyBeanMethods = false)
class BillingConfig {

    @Bean
    StoreVerifiers storeVerifiers(BillingProperties props) {
        return new StoreVerifiers(Map.of(
                "ios", new AppStoreVerifier(props.appstore(), AppStoreVerifier.appleRoots()),
                "android", new PlayVerifier(props.play())));
    }
}
