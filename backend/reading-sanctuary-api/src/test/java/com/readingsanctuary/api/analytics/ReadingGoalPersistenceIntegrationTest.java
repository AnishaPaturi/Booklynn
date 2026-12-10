package com.readingsanctuary.api.analytics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.LocalDate;
import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpStatus;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.readingsanctuary.api.analytics.dto.ReadingGoalRequest;
import com.readingsanctuary.api.analytics.enums.GoalPeriod;
import com.readingsanctuary.api.analytics.enums.GoalType;
import com.readingsanctuary.api.analytics.service.ReadingGoalService;
import com.readingsanctuary.api.user.entity.User;
import com.readingsanctuary.api.user.repository.UserRepository;

@SpringBootTest
@Transactional
class ReadingGoalPersistenceIntegrationTest {
    @Autowired ReadingGoalService goals;
    @Autowired UserRepository users;

    @Test
    void createsAnnualGoalRejectsOverlapAndCanUpdateItsOwnOpenEndedRange() {
        User user = new User("goal-" + UUID.randomUUID() + "@example.com", "hashed",
                "Onboarding test reader", null, null, null);
        user.setActive(true);
        UUID owner = users.saveAndFlush(user).getId();
        LocalDate start = LocalDate.of(2026, 12, 10);
        var request = new ReadingGoalRequest(GoalType.BOOKS_COMPLETED, 24,
                GoalPeriod.YEARLY, start, start.withDayOfYear(start.lengthOfYear()));

        var created = goals.createGoal(owner, request);
        assertThat(goals.getGoals(owner)).singleElement()
                .satisfies(goal -> {
                    assertThat(goal.id()).isEqualTo(created.id());
                    assertThat(goal.targetValue()).isEqualTo(24);
                    assertThat(goal.isActive()).isTrue();
                });
        var openEnded = new ReadingGoalRequest(GoalType.BOOKS_COMPLETED, 30,
                GoalPeriod.YEARLY, start, null);
        assertThat(goals.updateGoal(owner, created.id(), openEnded).targetValue())
                .isEqualTo(30);
        assertThat(goals.getGoal(owner, created.id()).endDate()).isNull();

        assertThatThrownBy(() -> goals.createGoal(owner, request))
                .isInstanceOfSatisfying(ResponseStatusException.class,
                        failure -> assertThat(failure.getStatusCode()).isEqualTo(HttpStatus.CONFLICT));
    }
}
